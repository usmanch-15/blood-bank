import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  appointmentAction,
  closeOutcome,
  isActiveAppointment,
  scheduleTimeError,
  selfCheckError,
  DAY_MS,
  HOUR_MS,
} from '../../src/domain/appointments';
import { nameLower, validateBloodDrive, validateHospital, validateSuggestion } from '../../src/domain/hospitals';

const NOW = Date.UTC(2026, 11, 6, 6, 0); // 2026-12-06 06:00 UTC

test('selfCheckError: age 18–65 whole years, weight ≥ 50 kg', () => {
  assert.equal(selfCheckError(18, 50), null);
  assert.equal(selfCheckError(65, 120.5), null);
  assert.match(selfCheckError(17, 60)!, /18–65/);
  assert.match(selfCheckError(66, 60)!, /18–65/);
  assert.match(selfCheckError(30.5, 60)!, /whole years/);
  assert.match(selfCheckError('30', 60)!, /whole years/);
  assert.match(selfCheckError(30, 49.9)!, /at least 50/);
  assert.match(selfCheckError(30, 400)!, /valid weight/);
  assert.match(selfCheckError(30, null)!, /weight/);
});

test('scheduleTimeError: not in the past, within 60 days', () => {
  assert.equal(scheduleTimeError(NOW + DAY_MS, null, NOW), null);
  assert.match(scheduleTimeError(NOW - HOUR_MS, null, NOW)!, /30 minutes/);
  assert.match(scheduleTimeError(NOW + 10 * 60_000, null, NOW)!, /30 minutes/);
  assert.equal(scheduleTimeError(NOW + 60 * DAY_MS, null, NOW), null);
  assert.match(scheduleTimeError(NOW + 60 * DAY_MS + 1, null, NOW)!, /60 days/);
  assert.match(scheduleTimeError(NaN, null, NOW)!, /date and time/);
});

test('scheduleTimeError: on or after the next eligible UTC day (90-day rule)', () => {
  const last = new Date(Date.UTC(2026, 9, 1, 15, 0)); // 2026-10-01 → eligible 2026-12-30
  const eligible = Date.UTC(2026, 11, 30);
  assert.match(scheduleTimeError(eligible - 1, last, NOW)!, /2026-12-30/);
  assert.equal(scheduleTimeError(eligible, last, NOW), null);
  // Donated long ago: no restriction.
  assert.equal(scheduleTimeError(NOW + DAY_MS, new Date(Date.UTC(2025, 0, 1)), NOW), null);
  // Next eligible day more than 60 days away: nothing can be booked.
  const recent = new Date(NOW - DAY_MS);
  assert.ok(scheduleTimeError(NOW + 59 * DAY_MS, recent, NOW));
});

test('appointmentAction: 24 h and 2 h reminders, each once', () => {
  const t = NOW + 30 * HOUR_MS;
  const base = { status: 'scheduled', scheduledAtMs: t, createdAtMs: NOW - 5 * DAY_MS };
  assert.equal(appointmentAction(base, t - 25 * HOUR_MS), null);
  assert.equal(appointmentAction(base, t - 24 * HOUR_MS), 'remind24');
  assert.equal(appointmentAction(base, t - 3 * HOUR_MS), 'remind24');
  assert.equal(appointmentAction({ ...base, reminder24SentAt: 1 }, t - 3 * HOUR_MS), null);
  assert.equal(appointmentAction({ ...base, reminder24SentAt: 1 }, t - 2 * HOUR_MS), 'remind2');
  // 24 h reminder missed (job down) — the 2 h window only sends the 2 h one.
  assert.equal(appointmentAction(base, t - HOUR_MS), 'remind2');
  assert.equal(appointmentAction({ ...base, reminder2SentAt: 1 }, t - HOUR_MS), null);
  assert.equal(appointmentAction(base, t + HOUR_MS), null);
  assert.equal(appointmentAction({ ...base, status: 'cancelled' }, t - HOUR_MS), null);
});

test('appointmentAction: skips reminder windows that began before booking', () => {
  const t = NOW + 5 * HOUR_MS;
  const booked = { status: 'scheduled', scheduledAtMs: t, createdAtMs: NOW };
  assert.equal(appointmentAction(booked, NOW + 10 * 60_000), null); // no "tomorrow" reminder
  assert.equal(appointmentAction(booked, t - HOUR_MS), 'remind2');
  const lastMinute = { status: 'scheduled', scheduledAtMs: NOW + HOUR_MS, createdAtMs: NOW };
  assert.equal(appointmentAction(lastMinute, NOW + 30 * 60_000), null);
});

test('appointmentAction: closes 12 h after the time; closeOutcome', () => {
  const t = NOW;
  const a = { status: 'scheduled', scheduledAtMs: t, createdAtMs: t - DAY_MS };
  assert.equal(appointmentAction(a, t + 12 * HOUR_MS - 1), null);
  assert.equal(appointmentAction(a, t + 12 * HOUR_MS), 'close');
  assert.equal(appointmentAction({ ...a, status: 'completed' }, t + DAY_MS), null);
  assert.equal(closeOutcome(t, null), 'missed');
  assert.equal(closeOutcome(t, new Date(t - 2 * DAY_MS)), 'missed');
  assert.equal(closeOutcome(t, new Date(t + HOUR_MS)), 'completed');
  assert.equal(closeOutcome(t, new Date(t - HOUR_MS)), 'completed');
});

test('isActiveAppointment blocks a second booking until overdue', () => {
  assert.equal(isActiveAppointment('scheduled', NOW + HOUR_MS, NOW), true);
  assert.equal(isActiveAppointment('scheduled', NOW - 11 * HOUR_MS, NOW), true);
  assert.equal(isActiveAppointment('scheduled', NOW - 12 * HOUR_MS, NOW), false);
  assert.equal(isActiveAppointment('cancelled', NOW + HOUR_MS, NOW), false);
});

test('validateHospital', () => {
  const ok = validateHospital({ name: '  Mayo   Hospital ', city: 'Lahore', address: 'Anarkali', lat: 31.57, lng: 74.31, phone: '042 99211100' });
  assert.ok(typeof ok === 'object');
  assert.equal(ok.name, 'Mayo   Hospital');
  assert.equal(ok.nameLower, 'mayo hospital');
  assert.equal(ok.verified, false);
  assert.equal(ok.nameUr, null);
  assert.equal(nameLower(' A  B '), 'a b');
  assert.match(validateHospital({ name: 'X', city: 'Lahore', lat: 1, lng: 1 }) as string, /Hospital name/);
  assert.match(validateHospital({ name: 'Mayo', city: 'Lahore', lat: 100, lng: 1 }) as string, /map/);
  assert.match(validateHospital({ name: 'Mayo', city: 'Lahore', lat: 1, lng: 1, phone: 'abc' }) as string, /phone/);
  assert.match(validateHospital({ name: 'Mayo', city: 'Lahore', lat: 1, lng: 1, role: 'admin' }) as string, /Unexpected/);
  assert.match(validateHospital(null) as string, /Invalid/);
});

test('validateSuggestion', () => {
  assert.ok(typeof validateSuggestion({ name: 'City Hospital', lat: 31, lng: 74 }) === 'object');
  assert.match(validateSuggestion({ name: '', lat: 31, lng: 74 }) as string, /name/);
});

test('validateBloodDrive', () => {
  const start = NOW + DAY_MS;
  const base = {
    title: 'Campus drive',
    location: 'UET Lahore',
    latitude: 31.57,
    longitude: 74.35,
    startDate: new Date(start).toISOString(),
    endDate: new Date(start + 6 * HOUR_MS).toISOString(),
    bloodGroupsNeeded: ['O+', 'O-', 'O+'],
  };
  const ok = validateBloodDrive(base, NOW);
  assert.ok(typeof ok === 'object');
  assert.deepEqual(ok.bloodGroupsNeeded, ['O+', 'O-']);
  assert.equal(ok.targetDonations, 100);
  assert.equal(ok.endMs - ok.startMs, 6 * HOUR_MS);
  assert.match(validateBloodDrive({ ...base, endDate: base.startDate }, NOW) as string, /end after/);
  assert.match(validateBloodDrive({ ...base, endDate: new Date(start + 15 * DAY_MS).toISOString() }, NOW) as string, /14 days/);
  assert.match(validateBloodDrive({ ...base, bloodGroupsNeeded: ['C+'] }, NOW) as string, /blood groups/);
  assert.match(validateBloodDrive({ ...base, targetDonations: 0 }, NOW) as string, /Target/);
  assert.match(validateBloodDrive({ ...base, startDate: 'x' }, NOW) as string, /Start time/);
  assert.match(validateBloodDrive({ ...base, startDate: NOW - 3 * DAY_MS, endDate: NOW - 2 * DAY_MS }, NOW) as string, /already ended/);
  assert.match(validateBloodDrive({ ...base, currentDonations: -1 }, NOW) as string, /Donations so far/);
});
