/**
 * Pure logic for certificates, donation disputes and rewards redemption
 * (docs/DATA_CONTRACT.md "v4 — Certificates, disputes, rewards").
 */
import { DocumentData } from 'firebase-admin/firestore';

export const CERT_PREFIX = 'BLOODBANK-CERT:';

/** Tiers by lifetime points (Bronze 0, Silver 1000, Gold 3000, Platinum 5000). */
export const TIERS = [
  { value: 'bronze', min: 0 },
  { value: 'silver', min: 1000 },
  { value: 'gold', min: 3000 },
  { value: 'platinum', min: 5000 },
] as const;

export function tierFor(points: number): string {
  let t: string = TIERS[0].value;
  for (const x of TIERS) if (points >= x.min) t = x.value;
  return t;
}

const num = (v: unknown): number => (typeof v === 'number' && Number.isFinite(v) ? v : 0);

/** Spendable points. */
export function spendableOf(user: DocumentData | undefined): number {
  return Math.max(0, Math.floor(num(user?.rewardPoints)));
}

/**
 * Lifetime (tier) points. Users created before v4 have no lifetimePoints:
 * their rewardPoints were never spent, so rewardPoints is the lifetime total.
 */
export function lifetimeOf(user: DocumentData | undefined): number {
  const v = user?.lifetimePoints;
  if (typeof v === 'number' && Number.isFinite(v)) return Math.max(0, Math.floor(v));
  return spendableOf(user);
}

/** a − b, never below 0. */
export function subFloor0(a: unknown, b: number): number {
  return Math.max(0, num(a) - b);
}

/** Accepts `BLOODBANK-CERT:<id>`, a bare id, or either with whitespace. Returns the id or null. */
export function parseCertificateCode(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  let s = raw.trim();
  if (s.toUpperCase().startsWith(CERT_PREFIX)) s = s.slice(CERT_PREFIX.length).trim();
  return /^[A-Za-z0-9_-]{1,260}$/.test(s) ? s : null;
}

export function firstName(name: unknown): string {
  if (typeof name !== 'string') return '';
  return name.trim().split(/\s+/)[0] ?? '';
}

export type CertificateResult =
  | { valid: true; bloodGroup: string; donationDate: string | null; hospitalName: string; donorFirstName: string; status: string }
  | { valid: false; reason: 'not_found' | 'cancelled' | 'disputed' | 'invalid'; status?: string };

/** Builds the public verification answer. Only non-private fields leave the server. */
export function certificateResult(
  donation: DocumentData | undefined,
  donationDateIso: string | null,
  fallbackName?: unknown,
): CertificateResult {
  if (!donation) return { valid: false, reason: 'not_found' };
  const status = typeof donation.status === 'string' ? donation.status : 'completed';
  if (status === 'cancelled' || status === 'disputed') return { valid: false, reason: status, status };
  if (status !== 'completed') return { valid: false, reason: 'invalid', status };
  return {
    valid: true,
    status,
    bloodGroup: typeof donation.bloodGroup === 'string' ? donation.bloodGroup : '',
    donationDate: donationDateIso,
    hospitalName: typeof donation.hospitalName === 'string' ? donation.hospitalName : '',
    donorFirstName: firstName(donation.donorName) || firstName(fallbackName),
  };
}

export const DISPUTE_REASONS = ['did_not_happen', 'wrong_details', 'blood_not_received', 'other'] as const;
export type DisputeReason = (typeof DISPUTE_REASONS)[number];
export const DISPUTE_REASON_LABELS: Record<DisputeReason, string> = {
  did_not_happen: 'The donation did not happen',
  wrong_details: 'The details are wrong',
  blood_not_received: 'The blood was not received',
  other: 'Other',
};
export const DISPUTE_MAX_PER_HOUR = 5;

/** Why a donation cannot be disputed by [uid], or null when it can. */
export function disputeBlocker(d: DocumentData, uid: string): string | null {
  if (d.donorId !== uid && d.requesterId !== uid) return 'forbidden';
  const s = d.status ?? 'completed';
  if (s === 'disputed') return 'This donation is already under review.';
  if (s === 'cancelled') return 'This donation was cancelled.';
  if (d.disputeResolvedAt != null) return 'This donation was already reviewed by an admin.';
  if (s !== 'completed') return 'Only completed donations can be disputed.';
  return null;
}

export const DISPUTE_OUTCOMES = ['completed', 'cancelled'] as const;

export const REDEMPTION_STATUSES = ['pending', 'fulfilled', 'cancelled'] as const;

export interface RewardItemInput {
  title: string;
  titleUr: string;
  description: string;
  costPoints: number;
  stock: number | null;
  active: boolean;
}

/** Validates an admin reward item payload; returns the clean item or an error message. */
export function validateRewardItem(raw: unknown): RewardItemInput | string {
  if (raw == null || typeof raw !== 'object' || Array.isArray(raw)) return 'item is required.';
  const o = raw as Record<string, unknown>;
  const allowed = ['title', 'titleUr', 'description', 'costPoints', 'stock', 'active'];
  const extra = Object.keys(o).filter((k) => !allowed.includes(k));
  if (extra.length) return `Unexpected field: ${extra[0]}.`;
  const str = (k: string, min: number, max: number): string | null => {
    const v = o[k] ?? '';
    if (typeof v !== 'string') return null;
    const s = v.trim();
    return s.length >= min && s.length <= max ? s : null;
  };
  const title = str('title', 1, 100);
  if (title === null) return 'title must be 1–100 characters.';
  const titleUr = str('titleUr', 0, 100);
  if (titleUr === null) return 'titleUr is too long (max 100).';
  const description = str('description', 0, 500);
  if (description === null) return 'description is too long (max 500).';
  const cost = o.costPoints;
  if (typeof cost !== 'number' || !Number.isInteger(cost) || cost < 1 || cost > 100000) {
    return 'costPoints must be a whole number between 1 and 100000.';
  }
  const stock = o.stock ?? null;
  if (stock !== null && (typeof stock !== 'number' || !Number.isInteger(stock) || stock < 0 || stock > 1000000)) {
    return 'stock must be empty (unlimited) or a whole number 0–1000000.';
  }
  const active = o.active ?? true;
  if (typeof active !== 'boolean') return 'active must be true or false.';
  return { title, titleUr, description, costPoints: cost, stock: stock as number | null, active };
}

/** Why [user] cannot redeem [item], or null when they can. */
export function redeemBlocker(item: DocumentData | undefined, user: DocumentData): string | null {
  if (!item) return 'This reward no longer exists.';
  if (item.active !== true) return 'This reward is not available right now.';
  if (item.stock != null && !(num(item.stock) > 0)) return 'This reward is out of stock.';
  const cost = num(item.costPoints);
  if (cost < 1) return 'This reward is not available right now.';
  if (spendableOf(user) < cost) return `You need ${cost} points for this reward (you have ${spendableOf(user)}).`;
  return null;
}
