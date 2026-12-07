/** Per-request chat rules (docs/DATA_CONTRACT.md "v3 — Chat"). Pure, unit-tested. */
import { isOpenStatus } from './workflow';

export const MAX_MESSAGE_LENGTH = 2000;
export const MESSAGE_TYPES = ['text', 'phone_share', 'image', 'system'] as const;
/** Types written by a participant (count as unread, push the other side). */
export const USER_MESSAGE_TYPES = ['text', 'phone_share', 'image'] as const;
/** Chat photos: Storage `chat/{conversationId}/{messageId}.jpg`, images only, < 5 MB (storage.rules). */
export const MAX_CHAT_IMAGE_BYTES = 5 * 1024 * 1024;
export function chatImagePath(conversationId: string, messageId: string): string {
  return `chat/${conversationId}/${messageId}.jpg`;
}
export type MessageType = (typeof MESSAGE_TYPES)[number];

/** Misuse report types (v1.1) a chat report may use. */
export const CHAT_REPORT_REASONS = ['fraud', 'misuse', 'fake_profile', 'harassment', 'other'] as const;
export type ChatReportReason = (typeof CHAT_REPORT_REASONS)[number];

/** Commitment statuses that keep the chat writable (completed: say thanks). */
export const CHAT_COMMITMENT_STATUSES = ['accepted', 'agreed', 'awaiting_confirmation', 'completed'] as const;

export function conversationIdFor(requestId: string, donorId: string): string {
  return `${requestId}_${donorId}`;
}

const CONVERSATION_ID_RE = /^[A-Za-z0-9_-]{3,300}$/;
export function isConversationId(v: unknown): v is string {
  return typeof v === 'string' && CONVERSATION_ID_RE.test(v);
}

/**
 * Whether the chat between requester and donor should be open, and if not,
 * why. Closed when the request is no longer open (fulfilled, cancelled,
 * expired) or the commitment ended (withdrawn, released, declined, missing).
 */
export function chatState(
  commitmentStatus: unknown,
  requestStatus: unknown,
): { open: true; reason: null } | { open: false; reason: string } {
  if (!isOpenStatus(requestStatus)) {
    const s = typeof requestStatus === 'string' && requestStatus ? requestStatus : 'closed';
    return { open: false, reason: `request_${s}` };
  }
  if (!(CHAT_COMMITMENT_STATUSES as readonly unknown[]).includes(commitmentStatus)) {
    const s = typeof commitmentStatus === 'string' && commitmentStatus ? commitmentStatus : 'missing';
    return { open: false, reason: `commitment_${s}` };
  }
  return { open: true, reason: null };
}

/** Human text for the system message posted when a chat closes. */
export function closedNotice(reason: string): string {
  switch (reason) {
    case 'request_fulfilled':
      return 'The request was fulfilled. This chat is now read-only.';
    case 'request_cancelled':
      return 'The request was cancelled. This chat is now read-only.';
    case 'request_expired':
      return 'The request expired. This chat is now read-only.';
    case 'commitment_withdrawn':
      return 'The donor withdrew. This chat is now read-only.';
    case 'commitment_released':
      return 'The donor was released. This chat is now read-only.';
    default:
      return 'This chat is now read-only.';
  }
}

/** Why a participant may not send right now, or null if they may. */
export function sendBlockedReason(
  conv: { participants?: unknown; closed?: unknown; blockedBy?: unknown },
  uid: string,
): string | null {
  const participants = Array.isArray(conv.participants) ? conv.participants : [];
  if (!participants.includes(uid)) return 'You are not part of this chat.';
  if (conv.closed === true) return 'This chat is closed.';
  const blocked = Array.isArray(conv.blockedBy) ? conv.blockedBy : [];
  if (blocked.includes(uid)) return 'You blocked this user. Unblock to send messages.';
  if (blocked.length > 0) return 'You cannot send messages in this chat.';
  return null;
}

/** The other participant, or null. */
export function otherParticipant(participants: unknown, uid: string): string | null {
  if (!Array.isArray(participants)) return null;
  const o = participants.find((p) => typeof p === 'string' && p !== uid);
  return typeof o === 'string' ? o : null;
}

/**
 * A server-written system message. `code` + `params` let the app show it in
 * the reader's language (lib: chat.sys.{code}); `text` is the English
 * fallback for old clients and admins.
 */
export function systemMessage(
  code: string,
  text: string,
  params: Record<string, string> = {},
): { senderId: 'system'; type: 'system'; text: string; code: string; params: Record<string, string> } {
  return { senderId: 'system', type: 'system', text, code, params };
}

/** System message posted when a chat closes for [reason]. */
export function closedSystemMessage(reason: string) {
  return systemMessage(`closed.${reason}`, closedNotice(reason));
}

/** Inbox / push preview of a message. */
export function messagePreview(type: unknown, text: unknown, max = 120): string {
  if (type === 'phone_share') return 'Shared a phone number';
  if (type === 'image') return '📷 Photo';
  const s = typeof text === 'string' ? text.replace(/\s+/g, ' ').trim() : '';
  return s.length > max ? s.slice(0, max - 1) + '…' : s;
}
