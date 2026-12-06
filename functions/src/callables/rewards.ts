/**
 * Rewards redemption (docs/DATA_CONTRACT.md "v4 — Certificates, disputes, rewards"; spec 6.2 "Use of points").
 *
 * users.rewardPoints = spendable balance; users.lifetimePoints = all points ever
 * earned (decides the tier, so redeeming never drops a tier).
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import { requireActiveCaller, payload, reqId, optId, reqEnum, optString, bad } from '../lib/guard';
import { notifyInTx } from '../lib/notify';
import { lifetimeOf, redeemBlocker, spendableOf, validateRewardItem } from '../domain/rewards';
import { auditInTx, requireAdminCaller } from './donations';

const opts = { region: REGION };
const items = () => db.collection('reward_items');
const redemptions = () => db.collection('redemptions');

// --------------------------------------------------------- manageRewardItem
export const manageRewardItem = onCall(opts, async (req) => {
  const caller = await requireAdminCaller(req);
  const p = payload(req.data, ['action', 'itemId', 'item']);
  const action = reqEnum(p, 'action', ['create', 'update', 'delete'] as const);
  const itemId = optId(p, 'itemId');
  if (action !== 'create' && !itemId) throw bad('itemId is required.');
  let item: ReturnType<typeof validateRewardItem> | null = null;
  if (action !== 'delete') {
    item = validateRewardItem(p.item);
    if (typeof item === 'string') throw bad(item);
  }
  const ref = action === 'create' ? items().doc() : items().doc(itemId!);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const now = FieldValue.serverTimestamp();
    if (action === 'create') {
      tx.create(ref, { ...(item as object), createdAt: now, createdBy: caller.uid, updatedAt: now, updatedBy: caller.uid });
    } else {
      if (!snap.exists) throw new HttpsError('not-found', 'Reward not found.');
      if (action === 'update') tx.update(ref, { ...(item as object), updatedAt: now, updatedBy: caller.uid });
      else tx.delete(ref);
    }
    auditInTx(tx, caller.uid, {
      action: `${action}_reward_item`,
      targetType: 'reward_item',
      targetId: ref.id,
      title: item && typeof item === 'object' ? item.title : snap.get('title') ?? null,
    });
  });
  return { itemId: ref.id };
});

// ------------------------------------------------------------- redeemReward
export const redeemReward = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['itemId']);
  const itemId = reqId(p, 'itemId');
  const ref = redemptions().doc();
  return db.runTransaction(async (tx) => {
    const userRef = col.users().doc(caller.uid);
    const [userSnap, itemSnap] = await Promise.all([tx.get(userRef), tx.get(items().doc(itemId))]);
    const user = userSnap.data()!;
    const item = itemSnap.exists ? itemSnap.data()! : undefined;
    const why = redeemBlocker(item, user);
    if (why) throw new HttpsError('failed-precondition', why);
    const cost = Number(item!.costPoints);
    const balance = spendableOf(user) - cost;
    tx.update(userRef, {
      rewardPoints: balance,
      // Freeze the tier basis for pre-v4 users before spending.
      lifetimePoints: lifetimeOf(user),
    });
    if (item!.stock != null) tx.update(itemSnap.ref, { stock: FieldValue.increment(-1) });
    const now = FieldValue.serverTimestamp();
    tx.create(ref, {
      userId: caller.uid,
      userName: user.name ?? '',
      itemId,
      title: item!.title ?? '',
      costPoints: cost,
      status: 'pending',
      createdAt: now,
      updatedAt: now,
    });
    return { redemptionId: ref.id, rewardPoints: balance };
  });
});

// --------------------------------------------------- adminUpdateRedemption
export const adminUpdateRedemption = onCall(opts, async (req) => {
  const caller = await requireAdminCaller(req);
  const p = payload(req.data, ['redemptionId', 'status', 'note']);
  const redemptionId = reqId(p, 'redemptionId');
  const status = reqEnum(p, 'status', ['fulfilled', 'cancelled'] as const);
  const note = optString(p, 'note', 1000);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(redemptions().doc(redemptionId));
    if (!snap.exists) throw new HttpsError('not-found', 'Redemption not found.');
    const r = snap.data()!;
    if (r.status !== 'pending') throw new HttpsError('failed-precondition', `This redemption is already ${r.status}.`);
    const itemSnap = status === 'cancelled' && typeof r.itemId === 'string' ? await tx.get(items().doc(r.itemId)) : null;
    const userSnap = status === 'cancelled' ? await tx.get(col.users().doc(r.userId)) : null;
    const now = FieldValue.serverTimestamp();
    let refunded = 0;
    if (status === 'cancelled' && userSnap?.exists && r.refunded !== true) {
      refunded = Number(r.costPoints) || 0;
      tx.update(userSnap.ref, { rewardPoints: FieldValue.increment(refunded) });
      if (itemSnap?.exists && itemSnap.get('stock') != null) tx.update(itemSnap.ref, { stock: FieldValue.increment(1) });
    }
    tx.update(snap.ref, {
      status,
      adminNote: note,
      handledBy: caller.uid,
      handledAt: now,
      updatedAt: now,
      ...(refunded ? { refunded: true } : {}),
    });
    auditInTx(tx, caller.uid, { action: `redemption_${status}`, targetType: 'redemption', targetId: redemptionId, refunded, note });
    notifyInTx(tx, r.userId, {
      title: status === 'fulfilled' ? 'Your reward is ready' : 'Reward redemption cancelled',
      body: status === 'fulfilled'
        ? `Your "${r.title}" redemption has been fulfilled.${note ? ` ${note}` : ''}`
        : `Your "${r.title}" redemption was cancelled and ${refunded} points were returned.${note ? ` ${note}` : ''}`,
      type: 'redemption_update',
      data: { redemptionId },
    });
    return { status, refunded };
  });
});
