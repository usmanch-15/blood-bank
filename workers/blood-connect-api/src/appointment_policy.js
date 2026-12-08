export const DAY_MS = 86_400_000;
export const MISSED_AFTER_MS = 12 * 60 * 60_000;
export const MAX_DAYS_AHEAD = 60;
export const MIN_LEAD_MS = 30 * 60_000;
export const REMINDER_24H_MS = 24 * 60 * 60_000;
export const REMINDER_2H_MS = 2 * 60 * 60_000;

export function selfCheckError(age, weightKg) {
  if (!Number.isInteger(age)) return 'Enter your age in whole years.';
  if (age < 18 || age > 65) return 'Donors must be 18–65 years old.';
  if (typeof weightKg !== 'number' || !Number.isFinite(weightKg)) {
    return 'Enter your weight in kg.';
  }
  if (weightKg < 50) return 'Donors must weigh at least 50 kg.';
  if (weightKg > 250) return 'Enter a valid weight in kg.';
  return null;
}

function millis(value) {
  if (typeof value?.toMillis === 'function') return value.toMillis();
  if (value instanceof Date) return value.getTime();
  if (typeof value === 'number') return value;
  if (typeof value === 'string') return Date.parse(value);
  return NaN;
}

export function scheduleTimeError(scheduledAtMs, lastDonation, nowMs) {
  if (!Number.isFinite(scheduledAtMs)) return 'Choose a date and time.';
  if (scheduledAtMs < nowMs + MIN_LEAD_MS) {
    return 'Choose a time at least 30 minutes from now.';
  }
  if (scheduledAtMs > nowMs + MAX_DAYS_AHEAD * DAY_MS) {
    return `You can book at most ${MAX_DAYS_AHEAD} days ahead.`;
  }
  const lastDonationMs = millis(lastDonation);
  if (Number.isFinite(lastDonationMs)
      && scheduledAtMs < lastDonationMs + 90 * DAY_MS) {
    return 'You are not yet eligible to donate again (90-day rule).';
  }
  return null;
}

export function isActiveAppointment(status, scheduledAt, nowMs) {
  const scheduledAtMs = millis(scheduledAt);
  return status === 'scheduled'
    && Number.isFinite(scheduledAtMs)
    && scheduledAtMs + MISSED_AFTER_MS > nowMs;
}

export function appointmentAction(appointment, nowMs) {
  if (appointment.status !== 'scheduled') return null;
  const scheduledAtMs = millis(appointment.scheduledAt);
  if (!Number.isFinite(scheduledAtMs)) return null;
  if (nowMs >= scheduledAtMs + MISSED_AFTER_MS) return 'close';
  if (nowMs >= scheduledAtMs) return null;
  const createdAtMs = millis(appointment.createdAt);
  if (nowMs >= scheduledAtMs - REMINDER_2H_MS) {
    return !appointment.reminder2SentAt
        && (!Number.isFinite(createdAtMs) || createdAtMs < scheduledAtMs - REMINDER_2H_MS)
      ? 'remind2'
      : null;
  }
  if (nowMs >= scheduledAtMs - REMINDER_24H_MS) {
    return !appointment.reminder24SentAt
        && (!Number.isFinite(createdAtMs) || createdAtMs < scheduledAtMs - REMINDER_24H_MS)
      ? 'remind24'
      : null;
  }
  return null;
}

export function closeAppointmentOutcome(scheduledAtMs, lastDonation) {
  const lastDonationMs = millis(lastDonation);
  return Number.isFinite(lastDonationMs) && lastDonationMs >= scheduledAtMs - DAY_MS
    ? 'completed'
    : 'missed';
}
