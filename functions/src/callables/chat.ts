/**
 * Chat callables (docs/DATA_CONTRACT.md "v3 — Chat"). Every call: signed-in,
 * active caller who is a participant of the conversation.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { DocumentData, FieldValue } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import { requireActiveCaller, payload, bad, reqEnum, optString } from '../lib/guard';
import { CHAT_REPORT_REASONS, isConversationId, otherParticipant, sendBlockedReason } from '../domain/chat';
import { checkRateLimit, normalizePhone } from '../domain/workflow';
import { chatCol } from '../triggers/chat';

const opts = { region: REGION };

/** reportConversation: at most this many reports per user per hour. */
export const MAX_CHAT_REPORTS_PER_HOUR = 10;
const HOUR_MS = 60 * 60 * 1000;

function conversationIdFrom(data: unknown, extra: string[] = []): { id: string; p: Record<string, unknown> } {
  const p = payload(data, ['conversationId', ...extra]);
  if (!isConversationId(p.conversationId)) throw bad('conversationId is missing or invalid.');
  return { id: p.conversationId, p };
}

/** Loads the conversation and checks the caller is a participant. */
async function participantConversation(id: string, uid: string): Promise<DocumentData> {
  const snap = await chatCol.conversation(id).get();
  if (!snap.exists) throw new HttpsError('not-found', 'This chat no longer exists.');
  const c = snap.data()!;
  if (!Array.isArray(c.participants) || !c.participants.includes(uid)) {
    throw new HttpsError('permission-denied', 'You are not part of this chat.');
  }
  return c;
}

// ------------------------------------------------------ markConversationRead
export const markConversationRead = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const { id } = conversationIdFrom(req.data);
  await participantConversation(id, caller.uid);
  await chatCol.conversation(id).update({
    [`unread.${caller.uid}`]: 0,
    [`lastReadAt.${caller.uid}`]: FieldValue.serverTimestamp(),
  });
  // Clear this chat's unread notifications so the bell matches the inbox.
  const notes = await col
    .notifications()
    .where('userId', '==', caller.uid)
    .where('type', '==', 'chat_message')
    .where('read', '==', false)
    .limit(200)
    .get();
  const mine = notes.docs.filter((n) => n.get('data')?.conversationId === id);
  if (mine.length) {
    const batch = db.batch();
    for (const n of mine) batch.update(n.ref, { read: true });
    await batch.commit();
  }
  return {};
});

// ------------------------------------------------------- blockUser / unblock
export const blockUser = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const { id } = conversationIdFrom(req.data);
  await participantConversation(id, caller.uid);
  await chatCol.conversation(id).update({ blockedBy: FieldValue.arrayUnion(caller.uid) });
  return {};
});

export const unblockUser = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const { id } = conversationIdFrom(req.data);
  await participantConversation(id, caller.uid);
  // Only removes the caller's own block; the other party's block stays.
  await chatCol.conversation(id).update({ blockedBy: FieldValue.arrayRemove(caller.uid) });
  return {};
});

// -------------------------------------------------------- reportConversation
export const reportConversation = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const { id, p } = conversationIdFrom(req.data, ['reason', 'details']);
  const reason = reqEnum(p, 'reason', CHAT_REPORT_REASONS);
  const details = optString(p, 'details', 2000);
  const c = await participantConversation(id, caller.uid);
  const reported = otherParticipant(c.participants, caller.uid);
  const ref = db.collection('misuse_reports').doc();
  const rlRef = col.rateLimit(caller.uid, 'chat_report');
  await db.runTransaction(async (tx) => {
    const rl = await tx.get(rlRef);
    const { allowed, kept } = checkRateLimit(rl.get('timestamps') ?? [], Date.now(), MAX_CHAT_REPORTS_PER_HOUR, HOUR_MS);
    if (!allowed) {
      throw new HttpsError(
        'resource-exhausted',
        `You can send at most ${MAX_CHAT_REPORTS_PER_HOUR} reports per hour. Please try again later.`,
      );
    }
    tx.set(rlRef, { uid: caller.uid, action: 'chat_report', timestamps: kept, updatedAt: FieldValue.serverTimestamp() });
    tx.create(ref, {
      reporterId: caller.uid,
      reportedUserId: reported,
      requestId: c.requestId ?? null,
      conversationId: id,
      reportType: reason,
      title: 'Chat report',
      description: details || `Reported from chat (${reason.replace('_', ' ')}).`,
      evidence: `conversations/${id}`,
      status: 'pending',
      createdAt: FieldValue.serverTimestamp(),
    });
  });
  return { reportId: ref.id };
});

// ---------------------------------------------------------- sharePhoneNumber
export const sharePhoneNumber = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const { id } = conversationIdFrom(req.data);
  const contact = await col.users().doc(caller.uid).collection('private').doc('contact').get();
  const phone = normalizePhone(contact.get('phone'));
  if (!phone) {
    throw new HttpsError('failed-precondition', 'Add your phone number in your profile first.');
  }
  const convRef = chatCol.conversation(id);
  const shared = await db.runTransaction(async (tx) => {
    const snap = await tx.get(convRef);
    if (!snap.exists) throw new HttpsError('not-found', 'This chat no longer exists.');
    const c = snap.data()!;
    const blocked = sendBlockedReason(c, caller.uid);
    if (blocked) {
      throw new HttpsError(
        c.participants?.includes?.(caller.uid) ? 'failed-precondition' : 'permission-denied',
        blocked,
      );
    }
    if (c.sharedPhones?.[caller.uid] === phone) return false; // already shared
    tx.update(convRef, { [`sharedPhones.${caller.uid}`]: phone });
    tx.create(convRef.collection('messages').doc(), {
      senderId: caller.uid,
      type: 'phone_share',
      text: phone,
      createdAt: FieldValue.serverTimestamp(),
    });
    return true;
  });
  return { shared, alreadyShared: !shared };
});
