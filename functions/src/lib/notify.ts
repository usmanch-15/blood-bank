import { FieldValue, Transaction, DocumentData } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, db } from './admin';
import { isMuted } from '../domain/workflow';

export type NotificationType =
  | 'new_request'
  | 'invitation'
  | 'donor_accepted'
  | 'donor_agreed'
  | 'donor_ready'
  | 'donor_on_the_way'
  | 'donor_arrived'
  | 'donor_withdrew'
  | 'donor_released'
  | 'donation_confirmed'
  | 'request_review'
  | 'request_expired'
  | 'sos_alert'
  | 'sos_update'
  | 'eligible_again'
  | 'admin_broadcast'
  | 'chat_message'
  | 'missed_call'
  | 'verification_update'
  | 'report_update'
  | 'donation_dispute'
  | 'redemption_update'
  | 'appointment_reminder';

export interface Message {
  title: string;
  body: string;
  type: NotificationType;
  /** Tap routing: requestId / sosId. Values must be strings (FCM data). */
  data?: Record<string, string>;
}

function doc(userId: string, m: Message) {
  return {
    userId,
    title: m.title,
    body: m.body,
    type: m.type,
    data: m.data ?? {},
    read: false,
    createdAt: FieldValue.serverTimestamp(),
  };
}

/**
 * Writes notifications/{id}. onNotificationCreated delivers the push.
 * When [prefs] is given and the user muted this type, nothing is written.
 */
export function notifyInTx(tx: Transaction, userId: string, m: Message, prefs?: unknown): void {
  if (isMuted(prefs, m.type)) return;
  tx.create(col.notifications().doc(), doc(userId, m));
}

export async function notify(userId: string, m: Message, prefs?: unknown): Promise<boolean> {
  if (prefs === undefined) {
    const u = await col.users().doc(userId).get();
    prefs = u.get('notificationPrefs');
  }
  if (isMuted(prefs, m.type)) return false;
  await col.notifications().add(doc(userId, m));
  return true;
}

/** Bulk notify already-loaded users (prefs respected). Returns uids notified. */
export async function notifyUsers(
  users: { uid: string; data: DocumentData }[],
  m: Message,
): Promise<string[]> {
  const sent: string[] = [];
  let batch = db.batch();
  let n = 0;
  for (const u of users) {
    if (isMuted(u.data.notificationPrefs, m.type)) continue;
    batch.create(col.notifications().doc(), doc(u.uid, m));
    sent.push(u.uid);
    if (++n % 400 === 0) {
      await batch.commit();
      batch = db.batch();
    }
  }
  if (n % 400 !== 0) await batch.commit();
  logger.info(`notified ${sent.length} users`, { type: m.type, data: m.data });
  return sent;
}

export async function notifyAdmins(m: Message): Promise<string[]> {
  const admins = await col.users().where('role', '==', 'admin').limit(50).get();
  return notifyUsers(
    admins.docs.map((d) => ({ uid: d.id, data: d.data() })),
    m,
  );
}
