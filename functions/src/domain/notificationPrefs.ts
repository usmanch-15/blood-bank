/**
 * Push delivery rules for users/{uid}.notificationPrefs (docs/DATA_CONTRACT.md
 * "Notification preferences"). Pure, unit-tested; applied by
 * triggers/notifications.ts before an FCM push / SMS fallback is sent.
 *
 * Two layers:
 * 1. Category mute (domain/workflow.ts prefKeysFor/isMuted, applied in
 *    lib/notify.ts): sos → sos_alert, bloodRequests → new_request,
 *    rewards/donationUpdates → eligible_again, announcements/bloodDrives →
 *    admin_broadcast. A muted category writes no inbox document at all.
 * 2. Push gate (this file): the inbox document is written, but no push/SMS is
 *    sent when
 *    - `enabled === false` (master switch): every notification type. Incoming
 *      voice calls are not notifications (callables/calls.ts pushes them
 *      directly) and still ring, so a call is never silently lost;
 *    - `rewards === false` (or legacy `donationUpdates === false`):
 *      donation_confirmed, redemption_update, eligible_again.
 */
import { isMuted } from './workflow';

/** Types covered by the "Rewards & eligibility" switch. */
export const REWARD_PUSH_TYPES = ['donation_confirmed', 'redemption_update', 'eligible_again'] as const;

/** Whether a push (or SMS fallback) may be sent for this notification. */
export function pushAllowed(prefs: unknown, type: unknown): boolean {
  if (!prefs || typeof prefs !== 'object') return true;
  const p = prefs as Record<string, unknown>;
  const t = typeof type === 'string' ? type : '';
  if (p.enabled === false) return false;
  if (isMuted(prefs, t)) return false;
  if ((REWARD_PUSH_TYPES as readonly string[]).includes(t) && (p.rewards === false || p.donationUpdates === false)) {
    return false;
  }
  return true;
}
