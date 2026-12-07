/** Request / commitment state machines (docs/DATA_CONTRACT.md v2). */
export const OPEN_REQUEST_STATUSES = ['pending', 'accepted', 'partially_fulfilled'] as const;
export const VISIBLE_REVIEW_STATUSES = ['not_required', 'approved'] as const;
export const ACTIVE_COMMITMENT_STATUSES = ['accepted', 'agreed', 'awaiting_confirmation'] as const;
export const POINTS_PER_DONATION = 50;

export type CommitmentAction = 'agree' | 'ready' | 'withdraw';

export function isOpenStatus(s: unknown): boolean {
  return (OPEN_REQUEST_STATUSES as readonly unknown[]).includes(s);
}

/** Legacy docs without reviewStatus are treated as not_required. */
export function isVisibleReview(s: unknown): boolean {
  return s == null || (VISIBLE_REVIEW_STATUSES as readonly unknown[]).includes(s);
}

export function isActiveCommitment(s: unknown): boolean {
  return (ACTIVE_COMMITMENT_STATUSES as readonly unknown[]).includes(s);
}

/** Open, review passed and not past requiredBy. */
export function isDiscoverable(
  req: { status?: unknown; reviewStatus?: unknown; requiredBy?: Date | null },
  now: Date = new Date(),
): boolean {
  if (!isOpenStatus(req.status)) return false;
  if (!isVisibleReview(req.reviewStatus)) return false;
  if (req.requiredBy && now.getTime() > req.requiredBy.getTime()) return false;
  return true;
}

/** Next commitment status for a donor action, or null if not allowed. */
export function nextCommitmentStatus(current: unknown, action: CommitmentAction): string | null {
  switch (action) {
    case 'agree':
      return current === 'accepted' ? 'agreed' : null;
    case 'ready':
      return current === 'agreed' ? 'awaiting_confirmation' : null;
    case 'withdraw':
      return isActiveCommitment(current) ? 'withdrawn' : null;
  }
}

/** Request status after a confirmed unit. */
export function statusAfterConfirm(unitsNeeded: number, unitsFulfilledAfter: number): string {
  return unitsFulfilledAfter >= unitsNeeded ? 'fulfilled' : 'partially_fulfilled';
}

/**
 * Request status after a commitment stops being active (withdraw/release),
 * given the number of active commitments left and units already fulfilled.
 */
export function statusAfterRelease(current: string, activeLeft: number, unitsFulfilled: number): string {
  if (!isOpenStatus(current)) return current;
  if (unitsFulfilled > 0) return 'partially_fulfilled';
  return activeLeft > 0 ? 'accepted' : 'pending';
}

/** Sliding-window rate limit. Returns the pruned list and whether the call is allowed. */
export function checkRateLimit(
  timestampsMs: number[],
  nowMs: number,
  max: number,
  windowMs: number,
): { allowed: boolean; kept: number[] } {
  const kept = timestampsMs.filter((t) => typeof t === 'number' && nowMs - t < windowMs);
  if (kept.length >= max) return { allowed: false, kept };
  return { allowed: true, kept: [...kept, nowMs] };
}

/** SOS search radius steps (km). */
export const SOS_RADIUS_STEPS = [5, 10, 25, 50];

/** Next radius, or null once the widest step is reached. */
export function nextSosRadius(current: number): number | null {
  const next = SOS_RADIUS_STEPS.find((s) => s > current);
  return next ?? null;
}

/** Notification preference key that can mute a notification type (default on). */
export function prefKeysFor(type: string): string[] {
  switch (type) {
    case 'sos_alert':
      return ['sos'];
    case 'new_request':
      return ['bloodRequests'];
    case 'eligible_again':
      return ['rewards', 'donationUpdates'];
    case 'admin_broadcast':
      return ['announcements', 'bloodDrives'];
    default:
      return []; // transactional notifications are always delivered
  }
}

export function isMuted(prefs: unknown, type: string): boolean {
  if (!prefs || typeof prefs !== 'object') return false;
  const p = prefs as Record<string, unknown>;
  return prefKeysFor(type).some((k) => p[k] === false);
}

/** Pakistani phone: 03XXXXXXXXX or +923XXXXXXXXX -> +923XXXXXXXXX, else null. */
export function normalizePhone(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const s = raw.trim().replace(/[\s\-()]/g, '');
  if (/^03\d{9}$/.test(s)) return '+92' + s.slice(1);
  if (/^\+923\d{9}$/.test(s)) return s;
  return null;
}

/**
 * Spec 6.5 safety: closed, expired (status or past requiredBy) and
 * under-review / rejected / flagged requests cannot be accepted, progressed
 * (agree / ready), invited to or confirmed. Returns the user-facing reason,
 * or null when the request is actionable.
 */
export function requestBlocker(
  req: { status?: unknown; reviewStatus?: unknown; requiredBy?: Date | null },
  now: Date = new Date(),
): string | null {
  if (!isOpenStatus(req.status)) return 'This request is no longer open.';
  if (req.requiredBy && now.getTime() > req.requiredBy.getTime()) return 'This request has expired.';
  if (!isVisibleReview(req.reviewStatus)) return 'This request is still being reviewed.';
  return null;
}

/** Status for an owner-closed request (spec 5.2 step 7). */
export function statusAfterOwnerClose(unitsFulfilled: number): 'fulfilled' | 'cancelled' {
  return unitsFulfilled >= 1 ? 'fulfilled' : 'cancelled';
}
