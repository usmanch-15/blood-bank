import { CallableRequest, HttpsError } from 'firebase-functions/v2/https';
import { DocumentData } from 'firebase-admin/firestore';
import { col } from './admin';
import { isBloodGroup, BloodGroup } from '../domain/compatibility';
import { URGENCIES, Urgency } from '../domain/ranking';

export interface Caller {
  uid: string;
  user: DocumentData;
  isAdmin: boolean;
}

/** Every callable: signed in, users doc exists, accountStatus active. */
export async function requireActiveCaller(req: CallableRequest<unknown>): Promise<Caller> {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Please sign in to continue.');
  const snap = await col.users().doc(uid).get();
  if (!snap.exists) throw new HttpsError('failed-precondition', 'Please complete your profile first.');
  const user = snap.data()!;
  if ((user.accountStatus ?? 'active') !== 'active') {
    throw new HttpsError('permission-denied', 'Your account is suspended. Please contact support.');
  }
  return { uid, user, isAdmin: user.role === 'admin' };
}

// ------------------------------------------------------------ validation
type Obj = Record<string, unknown>;

export function payload(data: unknown, allowed: string[]): Obj {
  if (data == null || typeof data !== 'object' || Array.isArray(data)) {
    throw bad('Invalid request.');
  }
  const extra = Object.keys(data as Obj).filter((k) => !allowed.includes(k));
  if (extra.length) throw bad(`Unexpected field: ${extra[0]}.`);
  return data as Obj;
}

export function bad(message: string): HttpsError {
  return new HttpsError('invalid-argument', message);
}

const ID_RE = /^[A-Za-z0-9_-]{1,128}$/;

export function reqId(o: Obj, key: string): string {
  const v = o[key];
  if (typeof v !== 'string' || !ID_RE.test(v)) throw bad(`${key} is missing or invalid.`);
  return v;
}

export function optId(o: Obj, key: string): string | undefined {
  return o[key] == null ? undefined : reqId(o, key);
}

export function reqString(o: Obj, key: string, min: number, max: number): string {
  const v = o[key];
  if (typeof v !== 'string') throw bad(`${key} is required.`);
  const s = v.trim();
  if (s.length < min || s.length > max) {
    throw bad(min > 0 ? `${key} must be ${min}–${max} characters.` : `${key} is too long (max ${max}).`);
  }
  return s;
}

export function optString(o: Obj, key: string, max: number, fallback = ''): string {
  return o[key] == null ? fallback : reqString(o, key, 0, max);
}

export function reqNumber(o: Obj, key: string, min: number, max: number): number {
  const v = o[key];
  if (typeof v !== 'number' || !Number.isFinite(v) || v < min || v > max) {
    throw bad(`${key} must be a number between ${min} and ${max}.`);
  }
  return v;
}

export function optNumber(o: Obj, key: string, min: number, max: number, fallback: number): number {
  return o[key] == null ? fallback : reqNumber(o, key, min, max);
}

export function reqInt(o: Obj, key: string, min: number, max: number): number {
  const v = reqNumber(o, key, min, max);
  if (!Number.isInteger(v)) throw bad(`${key} must be a whole number.`);
  return v;
}

export function optInt(o: Obj, key: string, min: number, max: number, fallback: number): number {
  return o[key] == null ? fallback : reqInt(o, key, min, max);
}

export function reqEnum<T extends string>(o: Obj, key: string, values: readonly T[]): T {
  const v = o[key];
  if (typeof v !== 'string' || !(values as readonly string[]).includes(v)) {
    throw bad(`${key} must be one of: ${values.join(', ')}.`);
  }
  return v as T;
}

export function reqBloodGroup(o: Obj, key: string): BloodGroup {
  const v = o[key];
  if (!isBloodGroup(v)) throw bad(`${key} must be a valid blood group.`);
  return v;
}

export function optUrgency(o: Obj, key: string): Urgency | undefined {
  return o[key] == null ? undefined : reqEnum(o, key, URGENCIES);
}

export function reqLatLng(o: Obj): { lat: number; lng: number } {
  return { lat: reqNumber(o, 'lat', -90, 90), lng: reqNumber(o, 'lng', -180, 180) };
}
