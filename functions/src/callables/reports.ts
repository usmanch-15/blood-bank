/**
 * submitReport — the only way to create a misuse_reports doc (v5; REAUDIT S5).
 * Rules deny direct client creates. 10 reports per hour per user
 * (rate_limits/{uid}_report). Idempotent on an optional client reportId.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import { requireActiveCaller, payload, reqEnum, reqString, optString, optId, bad } from '../lib/guard';
import { checkRateLimit } from '../domain/workflow';
import { notifyAdmins } from '../lib/notify';

const opts = { region: REGION };

export const REPORT_TYPES = ['fraud', 'misuse', 'fake_profile', 'harassment', 'other'] as const;
export const REPORTS_MAX_PER_HOUR = 10;
const HOUR_MS = 3_600_000;

export const submitReport = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['reportId', 'reportType', 'title', 'description', 'evidence', 'reportedUserId', 'requestId']);
  const reportType = reqEnum(p, 'reportType', REPORT_TYPES);
  const title = optString(p, 'title', 200);
  const description = reqString(p, 'description', 1, 2000);
  const evidence = optString(p, 'evidence', 2048);
  const reportedUserId = optId(p, 'reportedUserId') ?? null;
  const requestId = optId(p, 'requestId') ?? null;
  const reportId = optId(p, 'reportId');
  if (reportedUserId === caller.uid) throw bad('You cannot report yourself.');

  const ref = reportId ? db.collection('misuse_reports').doc(reportId) : db.collection('misuse_reports').doc();
  const created = await db.runTransaction(async (tx) => {
    const rlRef = col.rateLimit(caller.uid, 'report');
    const [existing, rl] = await Promise.all([tx.get(ref), tx.get(rlRef)]);
    if (existing.exists) {
      if (existing.get('reporterId') === caller.uid) return false; // retry
      throw new HttpsError('already-exists', 'This report id is already in use.');
    }
    const { allowed, kept } = checkRateLimit(rl.get('timestamps') ?? [], Date.now(), REPORTS_MAX_PER_HOUR, HOUR_MS);
    if (!allowed) {
      throw new HttpsError('resource-exhausted', `You can send at most ${REPORTS_MAX_PER_HOUR} reports per hour. Please try again later.`);
    }
    const now = FieldValue.serverTimestamp();
    tx.set(rlRef, { uid: caller.uid, action: 'report', timestamps: kept, updatedAt: now });
    tx.create(ref, {
      reporterId: caller.uid,
      reportedUserId,
      requestId,
      reportType,
      title,
      description,
      evidence: evidence || null,
      status: 'pending',
      createdAt: now,
    });
    return true;
  });
  if (created) {
    await notifyAdmins({ title: 'New misuse report', body: 'A user filed a report.', type: 'report_update', data: { reportId: ref.id } });
  }
  return { reportId: ref.id, created };
});
