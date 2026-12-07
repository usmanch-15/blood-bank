/**
 * Chat triggers (docs/DATA_CONTRACT.md "v3 — Chat").
 * - onCommitmentWrittenChat: creates / reopens / closes conversations/{requestId}_{donorId}.
 * - onRequestClosedChat: request fulfilled/cancelled/expired → its chats become read-only.
 * - onChatMessageCreated: inbox preview, unread counter, chat_message notification (push).
 */
import { onDocumentCreated, onDocumentUpdated, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, db, REGION } from '../lib/admin';
import { notify } from '../lib/notify';
import {
  chatState,
  closedSystemMessage,
  conversationIdFor,
  messagePreview,
  otherParticipant,
  systemMessage,
  USER_MESSAGE_TYPES,
} from '../domain/chat';
import { isOpenStatus } from '../domain/workflow';

export const chatCol = {
  conversations: () => db.collection('conversations'),
  conversation: (id: string) => db.collection('conversations').doc(id),
  messages: (id: string) => db.collection('conversations').doc(id).collection('messages'),
};

/**
 * Brings conversations/{requestId}_{donorId} in line with the current
 * commitment + request state. Reads live documents (not event payloads), so
 * out-of-order trigger deliveries converge. Idempotent.
 * Returns what happened (for tests / logs).
 */
export async function reconcileConversation(
  requestId: string,
  donorId: string,
): Promise<'created' | 'closed' | 'reopened' | 'unchanged' | 'skipped'> {
  const id = conversationIdFor(requestId, donorId);
  const convRef = chatCol.conversation(id);
  return db.runTransaction(async (tx) => {
    const [cSnap, rSnap, convSnap] = await Promise.all([
      tx.get(col.commitment(requestId, donorId)),
      tx.get(col.request(requestId)),
      tx.get(convRef),
    ]);
    if (!rSnap.exists) return 'skipped';
    const r = rSnap.data()!;
    const state = chatState(cSnap.exists ? cSnap.get('status') : null, r.status);
    const now = FieldValue.serverTimestamp();

    if (!convSnap.exists) {
      if (!state.open || !cSnap.exists) return 'skipped';
      const requesterId: string = r.requesterId;
      tx.create(convRef, {
        requestId,
        requesterId,
        donorId,
        participants: [requesterId, donorId],
        participantNames: {
          [requesterId]: String(r.requesterName ?? '') || 'Requester',
          [donorId]: String(cSnap.get('donorName') ?? '') || 'Donor',
        },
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
        createdAt: now,
      });
      return 'created';
    }

    const wasClosed = convSnap.get('closed') === true;
    // v4 pre-accept chat: the donor accepted → it becomes a normal chat.
    if (convSnap.get('preAccept') === true && cSnap.exists && state.open) {
      tx.update(convRef, { preAccept: false, closed: false, closedReason: null });
      const donorName = String(cSnap.get('donorName') ?? '') || 'The donor';
      tx.create(convRef.collection('messages').doc(), {
        ...systemMessage('donor_accepted', `${donorName} accepted the request.`, { name: donorName }),
        createdAt: now,
      });
      return wasClosed ? 'reopened' : 'unchanged';
    }
    if (state.open === !wasClosed) return 'unchanged';
    if (state.open) {
      tx.update(convRef, { closed: false, closedReason: null });
      tx.create(convRef.collection('messages').doc(), {
        ...systemMessage('reopened', 'The chat is open again.'),
        createdAt: now,
      });
      return 'reopened';
    }
    tx.update(convRef, { closed: true, closedReason: state.reason });
    tx.create(convRef.collection('messages').doc(), {
      ...closedSystemMessage(state.reason),
      createdAt: now,
    });
    return 'closed';
  });
}

export const onCommitmentWrittenChat = onDocumentWritten(
  { region: REGION, document: 'blood_requests/{requestId}/commitments/{donorId}' },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (before && after && before.status === after.status) return; // timestamps only
    const { requestId, donorId } = event.params;
    const result = await reconcileConversation(requestId, donorId);
    logger.info('chat reconcile (commitment)', { requestId, donorId, result });
  },
);

export const onRequestClosedChat = onDocumentUpdated(
  { region: REGION, document: 'blood_requests/{requestId}' },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;
    if (!isOpenStatus(before.status) || isOpenStatus(after.status)) return;
    const requestId = event.params.requestId;
    const open = await chatCol
      .conversations()
      .where('requestId', '==', requestId)
      .where('closed', '==', false)
      .get();
    for (const d of open.docs) await reconcileConversation(requestId, d.get('donorId'));
    logger.info('chat reconcile (request closed)', { requestId, count: open.size });
  },
);

export const onChatMessageCreated = onDocumentCreated(
  { region: REGION, document: 'conversations/{conversationId}/messages/{messageId}' },
  async (event) => {
    const m = event.data?.data();
    if (!m) return;
    const conversationId = event.params.conversationId;
    const convRef = chatCol.conversation(conversationId);
    const isUserMessage = (USER_MESSAGE_TYPES as readonly unknown[]).includes(m.type);
    const at = m.createdAt instanceof Timestamp ? m.createdAt : Timestamp.now();

    const recipient = await db.runTransaction(async (tx) => {
      const conv = await tx.get(convRef);
      if (!conv.exists) return null;
      const prevAt = conv.get('lastMessageAt');
      const update: Record<string, unknown> = {};
      // Never move the preview backwards (triggers may arrive out of order).
      if (!(prevAt instanceof Timestamp) || prevAt.toMillis() <= at.toMillis()) {
        update.lastMessage = messagePreview(m.type, m.text);
        // Lets the inbox show the preview in the reader's language.
        update.lastMessageType = typeof m.type === 'string' ? m.type : 'text';
        update.lastMessageCode = m.type === 'system' && typeof m.code === 'string' ? m.code : null;
        update.lastMessageParams = m.type === 'system' && m.params && typeof m.params === 'object' ? m.params : {};
        update.lastMessageAt = at;
        update.lastSenderId = isUserMessage ? m.senderId : null;
      }
      const other = isUserMessage ? otherParticipant(conv.get('participants'), m.senderId) : null;
      if (other) update[`unread.${other}`] = FieldValue.increment(1);
      // A sent message ends the sender's "typing…" indicator.
      if (isUserMessage && typeof m.senderId === 'string' && conv.get(`typing.${m.senderId}`) != null) {
        update[`typing.${m.senderId}`] = FieldValue.delete();
      }
      if (Object.keys(update).length) tx.update(convRef, update);
      return other ? { uid: other, conv: conv.data()! } : null;
    });
    if (!recipient) return;

    const names = (recipient.conv.participantNames ?? {}) as Record<string, string>;
    const senderName = names[m.senderId] || 'New message';
    await notify(recipient.uid, {
      title: senderName,
      body: m.type === 'phone_share' ? `${senderName} shared their phone number with you.` : messagePreview(m.type, m.text),
      type: 'chat_message',
      data: { conversationId, requestId: String(recipient.conv.requestId ?? '') },
    });
  },
);
