/**
 * Pure helpers for the admin panel callables (docs/DATA_CONTRACT.md "v3 — Admin").
 * No Firebase imports here so everything is unit-testable.
 */

export const BLOOD_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'] as const;
export const REQUEST_STATUSES = ['pending', 'accepted', 'partially_fulfilled', 'fulfilled', 'cancelled', 'expired'] as const;
export const URGENCY_VALUES = ['critical', 'urgent', 'normal', 'low'] as const;

export const ANALYTICS_CACHE_MS = 5 * 60 * 1000;
export const DAY_MS = 86_400_000;
export const MAX_RANGE_DAYS = 366;

// ------------------------------------------------------------------ analytics

export interface DateRange {
  from: Date;
  to: Date;
}

/**
 * Parses optional ISO dates. Defaults to the last 30 days. Returns null when
 * the input is malformed, reversed or longer than [MAX_RANGE_DAYS].
 */
export function parseRange(from: unknown, to: unknown, now: Date = new Date()): DateRange | null {
  const parse = (v: unknown): Date | null | undefined => {
    if (v == null || v === '') return undefined;
    if (typeof v !== 'string' || v.length > 40) return null;
    const d = new Date(v);
    return Number.isNaN(d.getTime()) ? null : d;
  };
  const f = parse(from);
  const t = parse(to);
  if (f === null || t === null) return null;
  const end = t ?? now;
  const start = f ?? new Date(end.getTime() - 30 * DAY_MS);
  if (start.getTime() > end.getTime()) return null;
  if (end.getTime() - start.getTime() > MAX_RANGE_DAYS * DAY_MS) return null;
  return { from: start, to: end };
}

/** Cache doc id for admin_cache/{id}: dates rounded to the minute. */
export function analyticsCacheKey(range: DateRange, bloodGroup: string | null): string {
  const m = (d: Date) => Math.floor(d.getTime() / 60_000).toString(36);
  const bg = bloodGroup ? bloodGroup.replace('+', 'p').replace('-', 'n') : 'all';
  return `analytics_${m(range.from)}_${m(range.to)}_${bg}`;
}

export function isFresh(computedAtMs: unknown, nowMs: number, ttlMs = ANALYTICS_CACHE_MS): boolean {
  return typeof computedAtMs === 'number' && nowMs - computedAtMs >= 0 && nowMs - computedAtMs < ttlMs;
}

function zeroMap(keys: readonly string[]): Record<string, number> {
  const out: Record<string, number> = {};
  for (const k of keys) out[k] = 0;
  return out;
}

export interface RequestRow {
  status?: unknown;
  bloodGroup?: unknown;
  urgency?: unknown;
  reviewStatus?: unknown;
}

export function summarizeRequests(rows: RequestRow[], bloodGroup: string | null) {
  const byStatus = zeroMap(REQUEST_STATUSES);
  const byBloodGroup = zeroMap(BLOOD_GROUPS);
  const byUrgency = zeroMap(URGENCY_VALUES);
  let total = 0;
  for (const r of rows) {
    if (bloodGroup && r.bloodGroup !== bloodGroup) continue;
    total++;
    const s = typeof r.status === 'string' ? r.status : 'pending';
    byStatus[s] = (byStatus[s] ?? 0) + 1;
    if (typeof r.bloodGroup === 'string' && r.bloodGroup in byBloodGroup) byBloodGroup[r.bloodGroup]++;
    const u = typeof r.urgency === 'string' ? r.urgency : 'normal';
    byUrgency[u] = (byUrgency[u] ?? 0) + 1;
  }
  return { total, byStatus, byBloodGroup, byUrgency };
}

export interface DonorRow {
  bloodGroup?: unknown;
  isAvailable?: unknown;
  verificationStatus?: unknown;
  accountStatus?: unknown;
  lastLoginAtMs?: number | null;
}

export function summarizeDonors(rows: DonorRow[], bloodGroup: string | null, nowMs: number) {
  let total = 0;
  let available = 0;
  let verified = 0;
  let active30d = 0;
  const byBloodGroup = zeroMap(BLOOD_GROUPS);
  for (const d of rows) {
    if (bloodGroup && d.bloodGroup !== bloodGroup) continue;
    if ((d.accountStatus ?? 'active') !== 'active') continue;
    total++;
    if (d.isAvailable === true) available++;
    if (d.verificationStatus === 'verified') verified++;
    if (typeof d.lastLoginAtMs === 'number' && nowMs - d.lastLoginAtMs <= 30 * DAY_MS) active30d++;
    if (typeof d.bloodGroup === 'string' && d.bloodGroup in byBloodGroup) byBloodGroup[d.bloodGroup]++;
  }
  return { total, available, verified, active30d, byBloodGroup };
}

// --------------------------------------------------------------------- export

/** Collections the admin may export, and keys always removed from each row. */
export const EXPORT_COLLECTIONS: Record<string, string[]> = {
  users: [
    'phoneNumber', 'phone', 'cnic', 'location', 'latitude', 'longitude',
    'approxLat', 'approxLng', 'notificationPrefs', 'fcmToken',
  ],
  blood_requests: ['contactPhone', 'contactNumber', 'phone'],
  donations: [],
  misuse_reports: [],
  verification_requests: [],
  awareness_banners: [],
  broadcasts: [],
  audit_logs: [],
};
export const EXPORT_PAGE_SIZE = 500;

const SENSITIVE_KEY = /(phone|cnic|password|token)/i;

export function isExportable(collection: unknown): collection is string {
  return typeof collection === 'string' && Object.prototype.hasOwnProperty.call(EXPORT_COLLECTIONS, collection);
}

/** Removes the collection's private keys and anything that looks like a phone/CNIC/token. */
export function stripPrivate(collection: string, data: Record<string, unknown>): Record<string, unknown> {
  const drop = new Set(EXPORT_COLLECTIONS[collection] ?? []);
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(data)) {
    if (drop.has(k) || SENSITIVE_KEY.test(k)) continue;
    out[k] = v;
  }
  return out;
}

// -------------------------------------------------------------------- banners

export interface BannerInput {
  titleEn: string;
  titleUr: string;
  bodyEn: string;
  bodyUr: string;
  imageUrl: string | null;
  priority: number;
  startAt: Date;
  endAt: Date | null;
  active: boolean;
}

/** Validates a banner payload. Returns the normalized banner or an error message. */
export function validateBanner(raw: unknown): BannerInput | string {
  if (raw == null || typeof raw !== 'object' || Array.isArray(raw)) return 'banner is required.';
  const b = raw as Record<string, unknown>;
  const allowed = ['titleEn', 'titleUr', 'bodyEn', 'bodyUr', 'imageUrl', 'priority', 'startAt', 'endAt', 'active'];
  const extra = Object.keys(b).find((k) => !allowed.includes(k));
  if (extra) return `Unexpected banner field: ${extra}.`;
  const str = (k: string, min: number, max: number): string | null => {
    const v = b[k] == null ? '' : b[k];
    if (typeof v !== 'string') return null;
    const s = v.trim();
    return s.length >= min && s.length <= max ? s : null;
  };
  const titleEn = str('titleEn', 1, 120);
  if (titleEn == null) return 'English title must be 1–120 characters.';
  const titleUr = str('titleUr', 0, 120);
  if (titleUr == null) return 'Urdu title is too long (max 120).';
  const bodyEn = str('bodyEn', 1, 500);
  if (bodyEn == null) return 'English text must be 1–500 characters.';
  const bodyUr = str('bodyUr', 0, 500);
  if (bodyUr == null) return 'Urdu text is too long (max 500).';
  let imageUrl: string | null = null;
  if (b.imageUrl != null && b.imageUrl !== '') {
    if (typeof b.imageUrl !== 'string' || b.imageUrl.length > 2048 || !/^https:\/\/\S+$/.test(b.imageUrl)) {
      return 'Image URL must be an https:// link.';
    }
    imageUrl = b.imageUrl;
  }
  const priority = b.priority == null ? 50 : b.priority;
  if (typeof priority !== 'number' || !Number.isInteger(priority) || priority < 0 || priority > 100) {
    return 'Priority must be a whole number from 0 to 100.';
  }
  const date = (v: unknown): Date | null | undefined => {
    if (v == null || v === '') return undefined;
    if (typeof v !== 'string') return null;
    const d = new Date(v);
    return Number.isNaN(d.getTime()) ? null : d;
  };
  const startAt = date(b.startAt);
  const endAt = date(b.endAt);
  if (startAt === null) return 'Start date is invalid.';
  if (endAt === null) return 'End date is invalid.';
  const start = startAt ?? new Date();
  if (endAt && endAt.getTime() <= start.getTime()) return 'End date must be after the start date.';
  const active = b.active == null ? true : b.active;
  if (typeof active !== 'boolean') return 'active must be true or false.';
  return { titleEn, titleUr, bodyEn, bodyUr, imageUrl, priority, startAt: start, endAt: endAt ?? null, active };
}

/** Whether a banner should be shown now (mirrors the Dart widget). */
export function isBannerLive(
  b: { active?: unknown; startAtMs?: number | null; endAtMs?: number | null },
  nowMs: number,
): boolean {
  if (b.active !== true) return false;
  if (typeof b.startAtMs === 'number' && nowMs < b.startAtMs) return false;
  if (typeof b.endAtMs === 'number' && nowMs >= b.endAtMs) return false;
  return true;
}

/** Marker doc id for de-duplicating banner events: one per user/day/event. */
export function bannerEventKey(uid: string, event: 'view' | 'click', now: Date): string {
  return `${uid}_${now.toISOString().slice(0, 10).replace(/-/g, '')}_${event}`;
}

// ----------------------------------------------------------------- broadcasts

export const AUDIENCES = ['all', 'donors', 'receivers'] as const;
export type Audience = (typeof AUDIENCES)[number];

export function audienceMatches(u: { isDonor?: unknown; isReceiver?: unknown; accountStatus?: unknown; role?: unknown }, audience: Audience): boolean {
  if ((u.accountStatus ?? 'active') !== 'active') return false;
  if (audience === 'donors') return u.isDonor === true;
  if (audience === 'receivers') return u.isReceiver === true;
  return true;
}

// --------------------------------------------------------------- verification

export const VERIFICATION_DECISIONS = ['approve', 'reject', 'more_info_needed'] as const;
export type VerificationDecision = (typeof VERIFICATION_DECISIONS)[number];
export const DOCUMENT_TYPES = ['cnic', 'donor_card', 'medical_report', 'other'] as const;

export function verificationOutcome(decision: VerificationDecision): {
  requestStatus: string;
  userStatus: string;
  title: string;
  body: string;
} {
  switch (decision) {
    case 'approve':
      return {
        requestStatus: 'approved',
        userStatus: 'verified',
        title: 'You are now a verified donor',
        body: 'An admin approved your verification. Your profile now shows the Verified badge.',
      };
    case 'reject':
      return {
        requestStatus: 'rejected',
        userStatus: 'rejected',
        title: 'Verification not approved',
        body: 'An admin could not approve your verification.',
      };
    case 'more_info_needed':
      return {
        requestStatus: 'more_info_needed',
        userStatus: 'unverified',
        title: 'More information needed',
        body: 'An admin needs more information to verify your profile. Please upload again.',
      };
  }
}

/** Donors may submit evidence unless a review is pending or they are verified. */
export function canSubmitVerification(userStatus: unknown): boolean {
  return userStatus !== 'pending' && userStatus !== 'verified';
}

const FILE_RE = /^[A-Za-z0-9._-]{1,100}$/;

/** Evidence paths must be `verification/{uid}/{file}` inside the caller's own folder. */
export function isOwnEvidencePath(path: unknown, uid: string): boolean {
  if (typeof path !== 'string') return false;
  const parts = path.split('/');
  return parts.length === 3 && parts[0] === 'verification' && parts[1] === uid && FILE_RE.test(parts[2]) && !parts[2].startsWith('.');
}

// -------------------------------------------------------------------- reports

export const REPORT_STATUSES = ['pending', 'investigating', 'resolved', 'dismissed'] as const;

// ------------------------------------------------------------------- requests

export const ADMIN_REQUEST_ACTIONS = ['close', 'cancel'] as const;
export type AdminRequestAction = (typeof ADMIN_REQUEST_ACTIONS)[number];

/** close = fulfilled outside the app; cancel = withdrawn by an admin. */
export function statusForAdminAction(action: AdminRequestAction): string {
  return action === 'close' ? 'fulfilled' : 'cancelled';
}
