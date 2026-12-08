import test from 'node:test';
import assert from 'node:assert/strict';
import {
  DAY_MS,
  MISSED_AFTER_MS,
  appointmentAction,
  closeAppointmentOutcome,
  isActiveAppointment,
  scheduleTimeError,
  selfCheckError,
} from '../src/appointment_policy.js';

const now = Date.UTC(2026, 0, 1, 12);

test('appointment self-check enforces whole age and safe weight bounds', () => {
  assert.equal(selfCheckError(18, 50), null);
  assert.equal(selfCheckError(65, 250), null);
  assert.match(selfCheckError(17, 60), /18–65/);
  assert.match(selfCheckError(30.5, 60), /whole years/);
  assert.match(selfCheckError(30, 49.9), /at least 50/);
  assert.match(selfCheckError(30, 250.1), /valid weight/);
});

test('booking window requires 30-minute lead and limits bookings to 60 days', () => {
  assert.equal(scheduleTimeError(now + 30 * 60_000, null, now), null);
  assert.match(scheduleTimeError(now + 29 * 60_000, null, now), /30 minutes/);
  assert.match(scheduleTimeError(now + 60 * DAY_MS + 1, null, now), /60 days/);
});

test('eligibility requires 90 full days after the last donation', () => {
  const lastDonation = new Date(Date.UTC(2025, 9, 1, 23, 59));
  const eligibleAt = lastDonation.getTime() + 90 * DAY_MS;
  assert.equal(scheduleTimeError(eligibleAt, lastDonation, eligibleAt - 60 * 60_000), null);
  assert.match(scheduleTimeError(eligibleAt - 1, lastDonation, eligibleAt - DAY_MS), /90-day/);
});

test('only scheduled appointments within the missed window block booking', () => {
  assert.equal(isActiveAppointment('scheduled', now + DAY_MS, now), true);
  assert.equal(isActiveAppointment('scheduled', now - MISSED_AFTER_MS, now), false);
  assert.equal(isActiveAppointment('cancelled', now + DAY_MS, now), false);
});

test('appointment reminders run once only if booked before the reminder window', () => {
  const scheduledAt = now + DAY_MS;
  assert.equal(appointmentAction({
    status: 'scheduled',
    scheduledAt,
    createdAt: now - 1,
  }, now), 'remind24');
  assert.equal(appointmentAction({
    status: 'scheduled',
    scheduledAt,
    createdAt: scheduledAt - 60 * 60_000,
  }, scheduledAt - 30 * 60_000), null);
  assert.equal(appointmentAction({
    status: 'scheduled',
    scheduledAt,
    createdAt: now - 1,
    reminder24SentAt: now,
  }, now), null);
  assert.equal(appointmentAction({
    status: 'scheduled',
    scheduledAt,
    createdAt: now - 1,
  }, scheduledAt - 60 * 60_000), 'remind2');
});

test('overdue appointment closes as completed only when donation was recorded', () => {
  const scheduledAt = now;
  assert.equal(appointmentAction({
    status: 'scheduled',
    scheduledAt,
  }, scheduledAt + MISSED_AFTER_MS), 'close');
  assert.equal(closeAppointmentOutcome(scheduledAt, scheduledAt - DAY_MS), 'completed');
  assert.equal(closeAppointmentOutcome(scheduledAt, scheduledAt - DAY_MS - 1), 'missed');
});
