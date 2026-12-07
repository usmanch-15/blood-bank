import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { FieldValue } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, messaging, REGION } from '../lib/admin';
import { maybeSendSmsFallback, smsSecrets } from '../lib/sms';
import { pushAllowed } from '../domain/notificationPrefs';

const INVALID_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
  'messaging/invalid-argument',
]);

/** notifications/{id} create → FCM push to devices/{uid}.tokens; prune bad tokens. */
export const onNotificationCreated = onDocumentCreated(
  { region: REGION, document: 'notifications/{notificationId}', secrets: smsSecrets() },
  async (event) => {
    const n = event.data?.data();
    if (!n || typeof n.userId !== 'string') return;
    // Preferences: master switch off / rewards muted → inbox only, no push.
    const user = await col.users().doc(n.userId).get();
    if (!pushAllowed(user.get('notificationPrefs'), n.type)) {
      logger.info('push skipped (preferences)', { userId: n.userId, type: n.type });
      return;
    }
    const device = await col.device(n.userId).get();
    const tokens: string[] = (device.get('tokens') ?? []).filter((t: unknown) => typeof t === 'string' && t);
    if (tokens.length === 0) {
      // No device: SMS fallback (SOS / critical only; off by default).
      await maybeSendSmsFallback(event.params.notificationId, n, false);
      return;
    }

    // Tap routing / mark-read keys are always present (empty string if absent).
    const data: Record<string, string> = {};
    for (const [k, v] of Object.entries(n.data ?? {})) data[k] = String(v ?? '');
    data.type = String(n.type ?? '');
    data.requestId = String(n.data?.requestId ?? '');
    data.sosId = String(n.data?.sosId ?? '');
    data.notificationId = event.params.notificationId;

    const res = await messaging().sendEachForMulticast({
      tokens: tokens.slice(0, 500),
      notification: { title: String(n.title ?? ''), body: String(n.body ?? '') },
      data,
      android: {
        priority: n.type === 'sos_alert' ? 'high' : 'normal',
        notification: { channelId: n.type === 'sos_alert' ? 'sos' : 'default' },
      },
    });
    if (res.successCount === 0) await maybeSendSmsFallback(event.params.notificationId, n, false);
    const invalid = res.responses
      .map((r, i) => (!r.success && r.error && INVALID_TOKEN_CODES.has(r.error.code) ? tokens[i] : null))
      .filter((t): t is string => t !== null);
    if (invalid.length) {
      await col.device(n.userId).update({
        tokens: FieldValue.arrayRemove(...invalid),
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
    logger.info('push sent', { userId: n.userId, ok: res.successCount, failed: res.failureCount, pruned: invalid.length });
  },
);
