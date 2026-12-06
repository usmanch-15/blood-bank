/**
 * SMS fallback (spec 6.8) via Twilio — DISABLED by default.
 *
 * Turned on only when BOTH:
 *  - param SMS_FALLBACK_ENABLED=true (functions/.env), and
 *  - secrets TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_FROM_NUMBER exist.
 * The secrets are bound to onNotificationCreated only when the flag is true at
 * deploy time, so a default deploy needs no Twilio secrets at all.
 *
 * Phone numbers are never logged in plain text: sms_log stores an unsalted
 * SHA-256 prefix plus the last two digits.
 */
import { createHash } from 'crypto';
import { DocumentData, FieldValue } from 'firebase-admin/firestore';
import { defineBoolean, defineSecret } from 'firebase-functions/params';
import { logger } from 'firebase-functions/v2';
import { col, db } from './admin';
import { checkRateLimit } from '../domain/workflow';

export const SMS_FALLBACK_ENABLED = defineBoolean('SMS_FALLBACK_ENABLED', {
  default: false,
  description: 'Send an SMS (Twilio) when an SOS / critical-request push cannot be delivered.',
});
export const TWILIO_ACCOUNT_SID = defineSecret('TWILIO_ACCOUNT_SID');
export const TWILIO_AUTH_TOKEN = defineSecret('TWILIO_AUTH_TOKEN');
export const TWILIO_FROM_NUMBER = defineSecret('TWILIO_FROM_NUMBER');

/** Secrets to bind on the trigger: none unless the flag is on at deploy time. */
export function smsSecrets() {
  return process.env.SMS_FALLBACK_ENABLED === 'true'
    ? [TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_FROM_NUMBER]
    : [];
}

export const SMS_MAX_PER_HOUR = 5;
const HOUR_MS = 3_600_000;
const PK_MOBILE = /^\+923\d{9}$/;

export const smsLog = (id: string) => db.collection('sms_log').doc(id);

export type SmsSkipReason =
  | 'disabled'
  | 'not_configured'
  | 'type'
  | 'push_delivered'
  | 'no_phone'
  | 'unverified'
  | 'rate_limited';

/** Only SOS alerts and new requests of critical urgency may fall back to SMS. */
export function smsEligibleType(type: unknown, urgency: unknown): boolean {
  if (type === 'sos_alert') return true;
  return type === 'new_request' && urgency === 'critical';
}

export interface SmsDecisionInput {
  enabled: boolean;
  configured: boolean;
  type: unknown;
  urgency: unknown;
  /** True when at least one FCM token accepted the push. */
  pushDelivered: boolean;
  phone: unknown;
  phoneVerified: unknown;
  /** rate_limits/{uid}_sms timestamps (ms). */
  recent: unknown;
  nowMs: number;
}

export type SmsDecision = { send: true; kept: number[] } | { send: false; reason: SmsSkipReason };

/** Pure decision used by the trigger (unit-tested). Cheapest checks first. */
export function decideSms(i: SmsDecisionInput): SmsDecision {
  if (!i.enabled) return { send: false, reason: 'disabled' };
  if (!i.configured) return { send: false, reason: 'not_configured' };
  if (!smsEligibleType(i.type, i.urgency)) return { send: false, reason: 'type' };
  if (i.pushDelivered) return { send: false, reason: 'push_delivered' };
  if (typeof i.phone !== 'string' || !PK_MOBILE.test(i.phone)) return { send: false, reason: 'no_phone' };
  if (i.phoneVerified !== true) return { send: false, reason: 'unverified' };
  const ts = Array.isArray(i.recent) ? (i.recent as number[]) : [];
  const { allowed, kept } = checkRateLimit(ts, i.nowMs, SMS_MAX_PER_HOUR, HOUR_MS);
  if (!allowed) return { send: false, reason: 'rate_limited' };
  return { send: true, kept };
}

/** Non-reversible reference to a phone for logs (never the number itself). */
export function phoneRef(phone: string): { phoneHash: string; phoneLast2: string } {
  return {
    phoneHash: createHash('sha256').update(phone).digest('hex').slice(0, 16),
    phoneLast2: phone.slice(-2),
  };
}

/** Short SMS text: no names, no hospital address. */
export function smsBody(title: unknown): string {
  const t = typeof title === 'string' && title.trim() ? title.trim() : 'Blood needed urgently';
  return `Blood Connect: ${t}. Open the app to respond.`.slice(0, 160);
}

export function smsEnabled(): boolean {
  return SMS_FALLBACK_ENABLED.value();
}

function credentials(): { sid: string; token: string; from: string } | null {
  const sid = TWILIO_ACCOUNT_SID.value();
  const token = TWILIO_AUTH_TOKEN.value();
  const from = TWILIO_FROM_NUMBER.value();
  return sid && token && from ? { sid, token, from } : null;
}

/** Sender seam (tests may replace it). Returns the provider message id. */
export type SmsSender = (to: string, body: string, creds: { sid: string; token: string; from: string }) => Promise<string>;

let sender: SmsSender = async (to, body, creds) => {
  const { default: twilio } = await import('twilio');
  const msg = await twilio(creds.sid, creds.token).messages.create({ to, from: creds.from, body });
  return msg.sid;
};

export function setSmsSenderForTest(s: SmsSender): void {
  sender = s;
}

/**
 * Called by onNotificationCreated after the push attempt. Never throws: SMS is
 * best-effort. Idempotent per notification (sms_log/{notificationId}).
 */
export async function maybeSendSmsFallback(
  notificationId: string,
  n: DocumentData,
  pushDelivered: boolean,
): Promise<SmsSkipReason | 'sent' | 'failed' | 'duplicate'> {
  try {
    // Cheap exits first: no reads at all while the feature is off.
    if (!smsEnabled()) return 'disabled';
    if (pushDelivered) return 'push_delivered';
    if (n.type !== 'sos_alert' && n.type !== 'new_request') return 'type';
    const creds = credentials();
    if (!creds) return 'not_configured';
    const uid: string = n.userId;
    let urgency: unknown = null;
    if (n.type === 'new_request' && typeof n.data?.requestId === 'string' && n.data.requestId) {
      urgency = (await col.request(n.data.requestId).get()).get('urgency');
    }

    const contactRef = col.users().doc(uid).collection('private').doc('contact');
    const rlRef = col.rateLimit(uid, 'sms');
    const logRef = smsLog(notificationId);
    const outcome = await db.runTransaction(async (tx) => {
      const [contact, rl, log] = await Promise.all([tx.get(contactRef), tx.get(rlRef), tx.get(logRef)]);
      if (log.exists) return { kind: 'duplicate' as const };
      const d = decideSms({
        enabled: true,
        configured: true,
        type: n.type,
        urgency,
        pushDelivered,
        phone: contact.get('phone'),
        phoneVerified: contact.get('phoneVerified'),
        recent: rl.get('timestamps'),
        nowMs: Date.now(),
      });
      if (!d.send) return { kind: 'skip' as const, reason: d.reason };
      const now = FieldValue.serverTimestamp();
      tx.set(rlRef, { uid, action: 'sms', timestamps: d.kept, updatedAt: now });
      const phone: string = contact.get('phone');
      tx.create(logRef, {
        userId: uid,
        notificationId,
        type: n.type,
        ...phoneRef(phone),
        status: 'sending',
        createdAt: now,
      });
      return { kind: 'send' as const, phone };
    });
    if (outcome.kind === 'duplicate') return 'duplicate';
    if (outcome.kind === 'skip') {
      logger.info('sms fallback skipped', { notificationId, reason: outcome.reason });
      return outcome.reason;
    }
    try {
      const providerId = await sender(outcome.phone, smsBody(n.title), creds);
      await logRef.update({ status: 'sent', providerId, sentAt: FieldValue.serverTimestamp() });
      logger.info('sms fallback sent', { notificationId, userId: uid });
      return 'sent';
    } catch (e) {
      const code = String((e as { code?: unknown }).code ?? 'error');
      await logRef.update({ status: 'failed', error: code, failedAt: FieldValue.serverTimestamp() });
      logger.warn('sms fallback failed', { notificationId, userId: uid, code });
      return 'failed';
    }
  } catch (e) {
    logger.error('sms fallback error', { notificationId, error: String((e as Error)?.message ?? e) });
    return 'failed';
  }
}
