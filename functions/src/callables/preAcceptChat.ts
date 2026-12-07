/**
 * Chat before the donor accepts (docs/DATA_CONTRACT.md "v4 — Pre-accept chat").
 *
 * startPreAcceptChat creates conversations/{requestId}_{donorId} with
 * preAccept:true (same shape as the v3 chat). When the donor later accepts,
 * reconcileConversation (triggers/chat.ts) flips preAccept to false and the
 * chat continues as a normal per-request chat. If the donor declines the
 * request, onDeclineClosePreAcceptChat makes the chat read-only; either side
 * can block with the existing blockUser callable.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, db, REGION } from '../lib/admin';
import { payload, reqId, requireActiveCaller } from '../lib/guard';
import { conversationIdFor, systemMessage } from '../domain/chat';
import { isCompatible } from '../domain/compatibility';
import { isOpenStatus, isVisibleReview } from '../domain/workflow';
import { chatCol } from '../triggers/chat';

/** Max pre-accept chats a requester may open per request (anti-spam). */
export const MAX_PRE_ACCEPT_CHATS_PER_REQUEST = 20;

export const DECLINED_NOTICE = 'The donor declined this request. This chat is now read-only.';

/**
 * Pure eligibility check. The requester may chat with an invited or
 * compatible donor; an invited donor may also open the chat themselves.
 */
export function preAcceptCheck(a: {
  callerId: string;
  donorId: string;
  requesterId: unknown;
  requestStatus: unknown;
  reviewStatus: unknown;
  requiredByMs: number | null;
  nowMs: number;
  requestBloodGroup: unknown;
  donor: { exists: boolean; accountStatus?: unknown; bloodGroup?: unknown; isDonor?: unknown };
  invited: boolean;
  declined: boolean;
}): { ok: true } | { ok: false; code: 'permission-denied' | 'failed-precondition' | 'not-found'; message: string } {
  const asRequester = a.requesterId === a.callerId;
  const asDonor = a.callerId === a.donorId;
  if (asRequester && asDonor) return { ok: false, code: 'permission-denied', message: 'You cannot chat with yourself.' };
  if (!asRequester && !asDonor) {
    return { ok: false, code: 'permission-denied', message: 'Only the requester can start this chat.' };
  }
  if (asDonor && !a.invited) {
    return { ok: false, code: 'permission-denied', message: 'You can message a requester after they invite you.' };
  }
  if (!isOpenStatus(a.requestStatus) || (a.requiredByMs != null && a.requiredByMs <= a.nowMs)) {
    return { ok: false, code: 'failed-precondition', message: 'This request is closed.' };
  }
  if (!isVisibleReview(a.reviewStatus)) {
    return { ok: false, code: 'failed-precondition', message: 'This request is still under review.' };
  }
  if (!a.donor.exists) return { ok: false, code: 'not-found', message: 'This donor no longer exists.' };
  if ((a.donor.accountStatus ?? 'active') !== 'active') {
    return { ok: false, code: 'failed-precondition', message: 'This donor cannot be contacted right now.' };
  }
  if (a.declined) return { ok: false, code: 'failed-precondition', message: 'This donor declined the request.' };
  if (!a.invited && !(a.donor.isDonor !== false && isCompatible(a.donor.bloodGroup, a.requestBloodGroup))) {
    return { ok: false, code: 'failed-precondition', message: "This donor's blood group does not match the request." };
  }
  return { ok: true };
}

export const startPreAcceptChat = onCall({ region: REGION }, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'donorId']);
  const requestId = reqId(p, 'requestId');
  const donorId = reqId(p, 'donorId');
  const id = conversationIdFor(requestId, donorId);
  const convRef = chatCol.conversation(id);

  const result = await db.runTransaction(async (tx) => {
    const rSnap = await tx.get(col.request(requestId));
    if (!rSnap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = rSnap.data()!;
    const [convSnap, donorSnap, inviteSnap, declineSnap, existing] = await Promise.all([
      tx.get(convRef),
      tx.get(col.users().doc(donorId)),
      tx.get(col.invite(requestId, donorId)),
      tx.get(col.decline(requestId, donorId)),
      tx.get(chatCol.conversations().where('requestId', '==', requestId).where('preAccept', '==', true).limit(MAX_PRE_ACCEPT_CHATS_PER_REQUEST + 1)),
    ]);
    // Who may open the chat is checked even when it already exists.
    if (r.requesterId !== caller.uid && caller.uid !== donorId) {
      throw new HttpsError('permission-denied', 'Only the requester can start this chat.');
    }
    if (convSnap.exists) {
      if (!(convSnap.get('participants') ?? []).includes(caller.uid)) {
        throw new HttpsError('permission-denied', 'You are not part of this chat.');
      }
      return { created: false };
    }
    const requiredBy = r.requiredBy instanceof Timestamp ? r.requiredBy.toMillis() : null;
    const check = preAcceptCheck({
      callerId: caller.uid,
      donorId,
      requesterId: r.requesterId,
      requestStatus: r.status,
      reviewStatus: r.reviewStatus,
      requiredByMs: requiredBy,
      nowMs: Date.now(),
      requestBloodGroup: r.bloodGroup,
      donor: {
        exists: donorSnap.exists,
        accountStatus: donorSnap.get('accountStatus'),
        bloodGroup: donorSnap.get('bloodGroup'),
        isDonor: donorSnap.get('isDonor'),
      },
      invited: inviteSnap.exists,
      declined: declineSnap.exists,
    });
    if (!check.ok) throw new HttpsError(check.code, check.message);
    if (existing.size >= MAX_PRE_ACCEPT_CHATS_PER_REQUEST) {
      throw new HttpsError('resource-exhausted', 'You have started many chats for this request. Wait for donors to reply.');
    }

    const requesterId: string = r.requesterId;
    const requesterName = String(r.requesterName ?? '') || 'Requester';
    const donorName = String(donorSnap.get('name') ?? '') || 'Donor';
    const now = FieldValue.serverTimestamp();
    tx.create(convRef, {
      requestId,
      requesterId,
      donorId,
      participants: [requesterId, donorId],
      participantNames: { [requesterId]: requesterName, [donorId]: donorName },
      requestBloodGroup: r.bloodGroup ?? '',
      hospitalName: r.hospitalName ?? '',
      lastMessage: '',
      lastMessageAt: now,
      lastSenderId: null,
      unread: { [requesterId]: 0, [donorId]: 0 },
      lastReadAt: {},
      sharedPhones: {},
      blockedBy: [],
      closed: false,
      closedReason: null,
      preAccept: true,
      startedBy: caller.uid,
      createdAt: now,
    });
    const group = String(r.bloodGroup ?? '');
    tx.create(convRef.collection('messages').doc(), {
      ...(caller.uid === requesterId
        ? systemMessage(
            'pre_accept_requester',
            `${requesterName} would like to talk about their ${group} request before you decide. You can reply, decline the request, or block.`,
            { name: requesterName, group },
          )
        : systemMessage('pre_accept_donor', `${donorName} has a question about this request before accepting.`, {
            name: donorName,
          })),
      createdAt: now,
    });
    return { created: true };
  });
  logger.info('pre-accept chat', { requestId, donorId, by: caller.uid, created: result.created });
  return { conversationId: id, created: result.created };
});

/** Donor declined the request → their pre-accept chat (if any) becomes read-only. */
export async function closePreAcceptOnDecline(requestId: string, donorId: string): Promise<boolean> {
  const convRef = chatCol.conversation(conversationIdFor(requestId, donorId));
  return db.runTransaction(async (tx) => {
    const [conv, commitment] = await Promise.all([tx.get(convRef), tx.get(col.commitment(requestId, donorId))]);
    if (!conv.exists || conv.get('preAccept') !== true || conv.get('closed') === true) return false;
    if (commitment.exists) return false; // the commitment triggers own this chat now
    tx.update(convRef, { closed: true, closedReason: 'donor_declined' });
    tx.create(convRef.collection('messages').doc(), {
      ...systemMessage('closed.donor_declined', DECLINED_NOTICE),
      createdAt: FieldValue.serverTimestamp(),
    });
    return true;
  });
}

export const onDeclineClosePreAcceptChat = onDocumentCreated(
  { region: REGION, document: 'blood_requests/{requestId}/declines/{uid}' },
  async (event) => {
    const { requestId, uid } = event.params;
    const closed = await closePreAcceptOnDecline(requestId, uid);
    if (closed) logger.info('pre-accept chat closed (declined)', { requestId, donorId: uid });
  },
);
