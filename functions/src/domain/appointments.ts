/**
 * Pure logic for donation appointments (docs/DATA_CONTRACT.md "v5 — Appointments,
 * hospitals, blood drives"; spec 6.2 "Schedule Donation").
 *
 * The age / weight self-check is self-declared by the donor. It is NOT medical
 * clearance: hospital staff make the final decision.
 */
import { nextEligibleDate } from './eligibility';

export const HOUR_MS = 3_600_000;
export const DAY_MS = 86_400_000;

/** Furthest ahead a donor may book. */
export const MAX_DAYS_AHEAD = 60;
/** Earliest booking: at least this far in the future. */
export const MIN_LEAD_MS = 30 * 60_000;
/** An appointment still "scheduled" this long after its time becomes missed (or completed). */
export const MISSED_AFTER_MS = 12 * HOUR_MS;
export const REMINDER_OFFSETS = { r24: 24 * HOUR_MS, r2: 2 * HOUR_MS } as const;

export const MIN_AGE = 18;
export const MAX_AGE = 65;
export const MIN_WEIGHT_KG = 50;
export const MAX_WEIGHT_KG = 250;

export const APPOINTMENT_STATUSES = ['scheduled', 'cancelled', 'completed', 'missed'] as const;
export type AppointmentStatus = (typeof APPOINTMENT_STATUSES)[number];

/** Self-check bounds: whole-year age 18–65, weight 50–250 kg. Returns an error message or null. */
export function selfCheckError(age: unknown, weightKg: unknown): string | null {
  if (typeof age !== 'number' || !Number.isInteger(age)) return 'Enter your age in whole years.';
  if (age < MIN_AGE || age > MAX_AGE) return `Donors must be ${MIN_AGE}–${MAX_AGE} years old.`;
  if (typeof weightKg !== 'number' || !Number.isFinite(weightKg)) return 'Enter your weight in kg.';
  if (weightKg < MIN_WEIGHT_KG) return `Donors must weigh at least ${MIN_WEIGHT_KG} kg.`;
  if (weightKg > MAX_WEIGHT_KG) return 'Enter a valid weight in kg.';
  return null;
}

/**
 * Checks the appointment time: not in the past (≥ 30 min ahead), at most 60
 * days ahead, and on or after the donor's next eligible UTC day (90-day rule).
 */
export function scheduleTimeError(scheduledAtMs: number, lastDonation: Date | null, nowMs: number): string | null {
  if (!Number.isFinite(scheduledAtMs)) return 'Choose a date and time.';
  if (scheduledAtMs < nowMs + MIN_LEAD_MS) return 'Choose a time at least 30 minutes from now.';
  if (scheduledAtMs > nowMs + MAX_DAYS_AHEAD * DAY_MS) {
    return `You can book at most ${MAX_DAYS_AHEAD} days ahead.`;
  }
  const next = nextEligibleDate(lastDonation);
  if (next && scheduledAtMs < next.getTime()) {
    return `You can book from ${next.toISOString().slice(0, 10)} (90-day rule).`;
  }
  return null;
}

export interface AppointmentState {
  status: string;
  scheduledAtMs: number;
  createdAtMs: number | null;
  reminder24SentAt?: unknown;
  reminder2SentAt?: unknown;
}

export type AppointmentAction = 'remind24' | 'remind2' | 'close' | null;

/**
 * What the schedule job should do now:
 * - `close` once 12 h have passed (then [closeOutcome] decides missed vs completed);
 * - `remind2` within 2 h before the time (once);
 * - `remind24` within 24 h before the time but more than 2 h before (once).
 * A reminder window that had already started when the appointment was booked
 * is skipped (booking 5 h ahead does not send a "tomorrow" reminder).
 */
export function appointmentAction(a: AppointmentState, nowMs: number): AppointmentAction {
  if (a.status !== 'scheduled') return null;
  const t = a.scheduledAtMs;
  if (nowMs >= t + MISSED_AFTER_MS) return 'close';
  if (nowMs >= t) return null;
  const created = a.createdAtMs ?? 0;
  const in2 = nowMs >= t - REMINDER_OFFSETS.r2;
  if (in2) {
    return !a.reminder2SentAt && created < t - REMINDER_OFFSETS.r2 ? 'remind2' : null;
  }
  if (nowMs >= t - REMINDER_OFFSETS.r24) {
    return !a.reminder24SentAt && created < t - REMINDER_OFFSETS.r24 ? 'remind24' : null;
  }
  return null;
}

/**
 * Closing an overdue appointment: `completed` when the donor's
 * lastDonationDate (server-set by confirmDonation) falls from one day before
 * the appointment onwards, otherwise `missed`.
 */
export function closeOutcome(scheduledAtMs: number, lastDonation: Date | null): 'completed' | 'missed' {
  if (lastDonation && lastDonation.getTime() >= scheduledAtMs - DAY_MS) return 'completed';
  return 'missed';
}

/** Scheduled appointments that still block a new booking (not yet overdue). */
export function isActiveAppointment(status: unknown, scheduledAtMs: number, nowMs: number): boolean {
  return status === 'scheduled' && scheduledAtMs + MISSED_AFTER_MS > nowMs;
}
