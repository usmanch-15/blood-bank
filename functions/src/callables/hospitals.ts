/**
 * Hospitals directory, user suggestions and blood drives
 * (docs/DATA_CONTRACT.md "v5 — Appointments, hospitals, blood drives"; spec 8.2).
 *
 * - `hospitals/{id}`: admin-managed via manageHospital (audit logged); any
 *   signed-in user reads. No hospital data is seeded: admins add real ones.
 * - `hospital_suggestions/{id}`: created by suggestHospital (rate limited),
 *   admin read; accepted (manageHospital create with suggestionId) or dismissed.
 * - `blood_drives/{id}`: admin-managed via manageBloodDrive.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import { requireActiveCaller, payload, optId, reqEnum, bad } from '../lib/guard';
import { checkRateLimit } from '../domain/workflow';
import { validateBloodDrive, validateHospital, validateSuggestion } from '../domain/hospitals';
import { DAY_MS } from '../domain/appointments';
import { auditInTx, requireAdminCaller } from './donations';

const opts = { region: REGION };
const hospitals = () => db.collection('hospitals');
const suggestions = () => db.collection('hospital_suggestions');
const drives = () => db.collection('blood_drives');

export const SUGGESTIONS_PER_DAY = 10;

// ------------------------------------------------------------ manageHospital
export const manageHospital = onCall(opts, async (req) => {
  const caller = await requireAdminCaller(req);
  const p = payload(req.data, ['action', 'hospitalId', 'hospital', 'verified', 'suggestionId']);
  const action = reqEnum(p, 'action', ['create', 'update', 'delete', 'set_verified', 'dismiss_suggestion'] as const);
  const hospitalId = optId(p, 'hospitalId');
  const suggestionId = optId(p, 'suggestionId');

  if (action === 'dismiss_suggestion') {
    if (!suggestionId) throw bad('suggestionId is required.');
    await db.runTransaction(async (tx) => {
      const ref = suggestions().doc(suggestionId);
      const s = await tx.get(ref);
      if (!s.exists) throw new HttpsError('not-found', 'Suggestion not found.');
      tx.update(ref, { status: 'dismissed', reviewedBy: caller.uid, reviewedAt: FieldValue.serverTimestamp() });
      auditInTx(tx, caller.uid, { action: 'dismiss_hospital_suggestion', targetType: 'hospital_suggestion', targetId: suggestionId, title: s.get('name') ?? null });
    });
    return {};
  }

  if (action !== 'create' && !hospitalId) throw bad('hospitalId is required.');
  let h: ReturnType<typeof validateHospital> | null = null;
  if (action === 'create' || action === 'update') {
    h = validateHospital(p.hospital);
    if (typeof h === 'string') throw bad(h);
  }
  if (action === 'set_verified' && typeof p.verified !== 'boolean') throw bad('verified must be true or false.');
  const ref = action === 'create' ? hospitals().doc() : hospitals().doc(hospitalId!);

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const sugRef = suggestionId ? suggestions().doc(suggestionId) : null;
    const sug = sugRef ? await tx.get(sugRef) : null;
    const now = FieldValue.serverTimestamp();
    if (action === 'create') {
      tx.create(ref, { ...(h as object), createdAt: now, createdBy: caller.uid, updatedAt: now, updatedBy: caller.uid });
      if (sugRef && sug?.exists) {
        tx.update(sugRef, { status: 'accepted', hospitalId: ref.id, reviewedBy: caller.uid, reviewedAt: now });
      }
    } else {
      if (!snap.exists) throw new HttpsError('not-found', 'Hospital not found.');
      if (action === 'update') tx.update(ref, { ...(h as object), updatedAt: now, updatedBy: caller.uid });
      else if (action === 'set_verified') tx.update(ref, { verified: p.verified, updatedAt: now, updatedBy: caller.uid });
      else tx.delete(ref);
    }
    auditInTx(tx, caller.uid, {
      action: `${action}_hospital`,
      targetType: 'hospital',
      targetId: ref.id,
      title: h && typeof h === 'object' ? h.name : snap.get('name') ?? null,
      ...(action === 'set_verified' ? { verified: p.verified } : {}),
      ...(suggestionId ? { suggestionId } : {}),
    });
  });
  return { hospitalId: ref.id };
});

// ------------------------------------------------------------ suggestHospital
export const suggestHospital = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['name', 'address', 'city', 'lat', 'lng']);
  const s = validateSuggestion(p);
  if (typeof s === 'string') throw bad(s);
  const ref = suggestions().doc();
  await db.runTransaction(async (tx) => {
    const rlRef = col.rateLimit(caller.uid, 'hospital_suggestion');
    const rl = await tx.get(rlRef);
    const { allowed, kept } = checkRateLimit(rl.get('timestamps') ?? [], Date.now(), SUGGESTIONS_PER_DAY, DAY_MS);
    if (!allowed) {
      throw new HttpsError('resource-exhausted', 'You have sent many suggestions today. Please try again tomorrow.');
    }
    tx.set(rlRef, { uid: caller.uid, action: 'hospital_suggestion', timestamps: kept, updatedAt: FieldValue.serverTimestamp() });
    tx.create(ref, { ...s, suggestedBy: caller.uid, status: 'pending', createdAt: FieldValue.serverTimestamp() });
  });
  return { suggestionId: ref.id };
});

// ----------------------------------------------------------- manageBloodDrive
export const manageBloodDrive = onCall(opts, async (req) => {
  const caller = await requireAdminCaller(req);
  const p = payload(req.data, ['action', 'driveId', 'drive']);
  const action = reqEnum(p, 'action', ['create', 'update', 'delete'] as const);
  const driveId = optId(p, 'driveId');
  if (action !== 'create' && !driveId) throw bad('driveId is required.');
  let fields: Record<string, unknown> | null = null;
  if (action !== 'delete') {
    const d = validateBloodDrive(p.drive, Date.now());
    if (typeof d === 'string') throw bad(d);
    const { startMs, endMs, ...rest } = d;
    fields = { ...rest, startDate: Timestamp.fromMillis(startMs), endDate: Timestamp.fromMillis(endMs) };
  }
  const ref = action === 'create' ? drives().doc() : drives().doc(driveId!);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const now = FieldValue.serverTimestamp();
    if (action === 'create') {
      tx.create(ref, { ...fields, createdAt: now, createdBy: caller.uid, updatedAt: now, updatedBy: caller.uid });
    } else {
      if (!snap.exists) throw new HttpsError('not-found', 'Blood drive not found.');
      if (action === 'update') tx.update(ref, { ...fields, updatedAt: now, updatedBy: caller.uid });
      else tx.delete(ref);
    }
    auditInTx(tx, caller.uid, {
      action: `${action}_blood_drive`,
      targetType: 'blood_drive',
      targetId: ref.id,
      title: fields ? fields.title : snap.get('title') ?? null,
    });
  });
  return { driveId: ref.id };
});
