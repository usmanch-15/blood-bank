/**
 * Appointment reminders (24 h and 2 h before) and closing overdue
 * appointments (+12 h → completed when the donation was confirmed, else
 * missed). docs/DATA_CONTRACT.md "v5 — Appointments, hospitals, blood drives".
 */
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, REGION, TIME_ZONE } from '../lib/admin';
import { notify } from '../lib/notify';
import { toDate } from '../domain/eligibility';
import { appointmentAction, closeOutcome, REMINDER_OFFSETS } from '../domain/appointments';
import { appointments } from '../callables/appointments';

/** "Sat 7 Dec, 10:30 am" in Pakistan time. */
export function formatPkt(ms: number): string {
  return new Intl.DateTimeFormat('en-GB', {
    timeZone: TIME_ZONE,
    weekday: 'short',
    day: 'numeric',
    month: 'short',
    hour: 'numeric',
    minute: '2-digit',
    hour12: true,
  }).format(new Date(ms));
}

export async function runAppointmentReminders(now = new Date()): Promise<{ reminded: number; closed: number }> {
  const nowMs = now.getTime();
  const snap = await appointments()
    .where('status', '==', 'scheduled')
    .where('scheduledAt', '<=', Timestamp.fromMillis(nowMs + REMINDER_OFFSETS.r24))
    .orderBy('scheduledAt')
    .limit(500)
    .get();
  let reminded = 0;
  let closed = 0;
  for (const d of snap.docs) {
    const scheduledAtMs = (d.get('scheduledAt') as Timestamp).toMillis();
    const action = appointmentAction(
      {
        status: d.get('status'),
        scheduledAtMs,
        createdAtMs: toDate(d.get('createdAt'))?.getTime() ?? null,
        reminder24SentAt: d.get('reminder24SentAt'),
        reminder2SentAt: d.get('reminder2SentAt'),
      },
      nowMs,
    );
    if (!action) continue;
    const donorId = d.get('donorId') as string;
    const hospital = d.get('hospitalName') ?? 'the hospital';
    if (action === 'close') {
      const user = await col.users().doc(donorId).get();
      const outcome = closeOutcome(scheduledAtMs, toDate(user.get('lastDonationDate')));
      await d.ref.update({ status: outcome, closedAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
      closed++;
      continue;
    }
    const field = action === 'remind24' ? 'reminder24SentAt' : 'reminder2SentAt';
    // Mark first so a crash never sends the same reminder twice.
    await d.ref.update({ [field]: FieldValue.serverTimestamp() });
    await notify(donorId, {
      title: action === 'remind24' ? 'Donation appointment tomorrow' : 'Donation appointment soon',
      body: `Your donation at ${hospital} is on ${formatPkt(scheduledAtMs)}. Eat well, drink water and bring your CNIC.`,
      type: 'appointment_reminder',
      data: { appointmentId: d.id },
    });
    reminded++;
  }
  return { reminded, closed };
}

export const appointmentReminders = onSchedule(
  { region: REGION, schedule: 'every 15 minutes', timeZone: TIME_ZONE },
  async () => {
    logger.info('appointment reminders', await runAppointmentReminders());
  },
);
