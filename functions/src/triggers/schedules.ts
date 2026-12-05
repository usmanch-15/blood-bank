import { onSchedule } from 'firebase-functions/v2/scheduler';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, REGION, TIME_ZONE } from '../lib/admin';
import { notify, notifyAdmins, notifyUsers } from '../lib/notify';
import { INTERVAL_DAYS, becameEligibleToday, toDate } from '../domain/eligibility';
import { OPEN_REQUEST_STATUSES, nextSosRadius } from '../domain/workflow';
import { releaseActiveCommitments } from '../services/commitments';
import { alertSosDonors } from '../services/sos';
import { closeSos } from '../callables/sos';

const opts = (schedule: string) => ({ region: REGION, schedule, timeZone: TIME_ZONE });

/** Open requests past requiredBy → expired; active commitments released. */
export async function runExpireRequests(now = new Date()): Promise<number> {
  const snap = await col
    .requests()
    .where('status', 'in', [...OPEN_REQUEST_STATUSES])
    .where('requiredBy', '<', Timestamp.fromDate(now))
    .limit(300)
    .get();
  for (const d of snap.docs) {
    await d.ref.update({ status: 'expired', updatedAt: FieldValue.serverTimestamp() });
    await releaseActiveCommitments(d.id, () => ({
      title: 'Request expired',
      body: 'A request you committed to has expired. You are free to help someone else.',
      type: 'donor_released',
      data: { requestId: d.id },
    }));
    await notify(d.get('requesterId'), {
      title: 'Your request expired',
      body: 'Your blood request passed its required-by time. Create a new one if you still need blood.',
      type: 'request_expired',
      data: { requestId: d.id },
    });
    if (d.get('isSos') === true) await closeSos(d.id, { cancelRequest: false });
  }
  return snap.size;
}

export const expireRequests = onSchedule(opts('every 30 minutes'), async () => {
  logger.info('expired requests', { count: await runExpireRequests() });
});

/** pending_review older than 2 h → notify admins once (escalatedAt marker). */
export async function runEscalateReviews(now = new Date()): Promise<number> {
  const cutoff = Timestamp.fromMillis(now.getTime() - 2 * 3_600_000);
  const snap = await col
    .requests()
    .where('reviewStatus', '==', 'pending_review')
    .where('createdAt', '<', cutoff)
    .limit(200)
    .get();
  const todo = snap.docs.filter((d) => !d.get('escalatedAt'));
  for (const d of todo) {
    await notifyAdmins({
      title: 'Review overdue',
      body: `${d.get('bloodGroup')} ${d.get('urgency')} request at ${d.get('hospitalName') ?? 'a hospital'} has waited over 2 hours.`,
      type: 'request_review',
      data: { requestId: d.id },
    });
    await d.ref.update({ escalatedAt: FieldValue.serverTimestamp() });
  }
  return todo.length;
}

export const escalateEmergencyReviews = onSchedule(opts('every 15 minutes'), async () => {
  logger.info('escalated reviews', { count: await runEscalateReviews() });
});

/** Donors whose 90-day interval ended today (UTC day) get a notification. */
export async function runDailyEligibility(now = new Date()): Promise<number> {
  const DAY = 86_400_000;
  const todayUtc = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  // lastDonationDate on UTC day (today − 90): [start, start + 1 day)
  const start = Timestamp.fromMillis(todayUtc - INTERVAL_DAYS * DAY);
  const end = Timestamp.fromMillis(todayUtc - (INTERVAL_DAYS - 1) * DAY);
  const snap = await col
    .users()
    .where('lastDonationDate', '>=', start)
    .where('lastDonationDate', '<', end)
    .limit(2000)
    .get();
  const users = snap.docs
    .filter((d) => (d.get('accountStatus') ?? 'active') === 'active')
    .filter((d) => becameEligibleToday(toDate(d.get('lastDonationDate')), now))
    .map((d) => ({ uid: d.id, data: d.data() }));
  const sent = await notifyUsers(users, {
    title: 'You can donate again',
    body: 'It has been 90 days since your last donation. You are eligible to save another life today!',
    type: 'eligible_again',
    data: {},
  });
  return sent.length;
}

export const dailyEligibilityCheck = onSchedule(opts('0 9 * * *'), async () => {
  logger.info('eligible-again notifications', { count: await runDailyEligibility() });
});

/** Every 5 min: each active SOS widens 5 → 10 → 25 → 50 km. */
export async function runSosWiden(now = new Date()): Promise<number> {
  const snap = await col.sosRequests().where('status', '==', 'active').limit(200).get();
  let widened = 0;
  for (const d of snap.docs) {
    const req = await col.request(d.get('requestId')).get();
    const rs = req.get('status');
    if (!req.exists || !OPEN_REQUEST_STATUSES.includes(rs)) {
      await closeSos(d.id, { cancelRequest: false });
      continue;
    }
    const last = toDate(d.get('lastWidenedAt')) ?? toDate(d.get('createdAt'));
    if (last && now.getTime() - last.getTime() < 4.5 * 60_000) continue;
    const next = nextSosRadius(Number(d.get('radiusStepKm')) || 0);
    if (next === null) continue;
    await alertSosDonors(d.id, next);
    widened++;
  }
  return widened;
}

export const sosWidenRadius = onSchedule(opts('every 5 minutes'), async () => {
  logger.info('sos widened', { count: await runSosWiden() });
});
