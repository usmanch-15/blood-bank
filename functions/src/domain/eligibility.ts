/**
 * 90-day donation interval on UTC calendar days. Exact port of
 * lib/utils/eligibility_checker.dart: a donor who last donated on UTC day D
 * is eligible again from UTC day D + 90 (00:00 UTC).
 */
export const INTERVAL_DAYS = 90;
const DAY_MS = 86_400_000;

export function utcDay(d: Date): number {
  return Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate());
}

/** First UTC day the donor may donate again; null = never donated. */
export function nextEligibleDate(last: Date | null): Date | null {
  if (!last) return null;
  return new Date(utcDay(last) + INTERVAL_DAYS * DAY_MS);
}

export function daysSinceLastDonation(last: Date | null, now: Date = new Date()): number | null {
  if (!last) return null;
  return Math.round((utcDay(now) - utcDay(last)) / DAY_MS);
}

export function isEligible(last: Date | null, now: Date = new Date()): boolean {
  const days = daysSinceLastDonation(last, now);
  return days === null || days >= INTERVAL_DAYS;
}

export function daysUntilEligible(last: Date | null, now: Date = new Date()): number {
  const days = daysSinceLastDonation(last, now);
  if (days === null) return 0;
  return Math.max(0, INTERVAL_DAYS - days);
}

/** True when the donor became eligible exactly on the UTC day of [now]. */
export function becameEligibleToday(last: Date | null, now: Date = new Date()): boolean {
  return daysSinceLastDonation(last, now) === INTERVAL_DAYS;
}

/** Tolerant conversion of Firestore Timestamp / Date / ISO string / millis. */
export function toDate(v: unknown): Date | null {
  if (v == null) return null;
  if (v instanceof Date) return isNaN(v.getTime()) ? null : v;
  if (typeof v === 'object' && typeof (v as { toDate?: unknown }).toDate === 'function') {
    return (v as { toDate: () => Date }).toDate();
  }
  if (typeof v === 'number') return new Date(v);
  if (typeof v === 'string') {
    const d = new Date(v);
    return isNaN(d.getTime()) ? null : d;
  }
  return null;
}
