/**
 * Pure validation for hospitals, hospital suggestions and blood drives
 * (docs/DATA_CONTRACT.md "v5 — Appointments, hospitals, blood drives").
 */
import { BLOOD_GROUPS } from './compatibility';
import { DAY_MS } from './appointments';

type Obj = Record<string, unknown>;

function str(o: Obj, key: string, min: number, max: number, label: string): string {
  const v = o[key];
  if (v == null && min === 0) return '';
  if (typeof v !== 'string') throw new Error(`${label} is required.`);
  const s = v.trim();
  if (s.length < min) throw new Error(`${label} is required.`);
  if (s.length > max) throw new Error(`${label} is too long (max ${max}).`);
  return s;
}

function coord(o: Obj, key: string, min: number, max: number): number {
  const v = o[key];
  if (typeof v !== 'number' || !Number.isFinite(v) || v < min || v > max) {
    throw new Error('Pick the location on the map.');
  }
  return v;
}

const PHONE_RE = /^\+?[0-9][0-9 -]{5,18}[0-9]$/;

function phone(o: Obj, key: string): string | null {
  const s = str(o, key, 0, 20, 'Phone');
  if (!s) return null;
  if (!PHONE_RE.test(s)) throw new Error('Enter a valid phone number.');
  return s;
}

/** Lower-cased, trimmed, single-spaced name used for prefix search. */
export function nameLower(name: string): string {
  return name.trim().toLowerCase().replace(/\s+/g, ' ');
}

export interface HospitalInput {
  name: string;
  nameUr: string | null;
  nameLower: string;
  city: string;
  address: string;
  lat: number;
  lng: number;
  phone: string | null;
  verified: boolean;
}

function attempt<T>(f: () => T): T | string {
  try {
    return f();
  } catch (e) {
    return (e as Error).message;
  }
}

/** Returns the clean hospital fields or an error message. */
export function validateHospital(raw: unknown): HospitalInput | string {
  if (raw == null || typeof raw !== 'object' || Array.isArray(raw)) return 'Invalid hospital.';
  const o = raw as Obj;
  const allowed = ['name', 'nameUr', 'city', 'address', 'lat', 'lng', 'phone', 'verified'];
  const extra = Object.keys(o).filter((k) => !allowed.includes(k));
  if (extra.length) return `Unexpected field: ${extra[0]}.`;
  return attempt(() => {
    const name = str(o, 'name', 2, 120, 'Hospital name');
    const nameUr = str(o, 'nameUr', 0, 120, 'Urdu name') || null;
    return {
      name,
      nameUr,
      nameLower: nameLower(name),
      city: str(o, 'city', 2, 60, 'City'),
      address: str(o, 'address', 0, 300, 'Address'),
      lat: coord(o, 'lat', -90, 90),
      lng: coord(o, 'lng', -180, 180),
      phone: phone(o, 'phone'),
      verified: o.verified === true,
    };
  });
}

export interface SuggestionInput {
  name: string;
  address: string;
  city: string;
  lat: number;
  lng: number;
}

export function validateSuggestion(raw: Obj): SuggestionInput | string {
  return attempt(() => ({
    name: str(raw, 'name', 2, 120, 'Hospital name'),
    address: str(raw, 'address', 0, 300, 'Address'),
    city: str(raw, 'city', 0, 60, 'City'),
    lat: coord(raw, 'lat', -90, 90),
    lng: coord(raw, 'lng', -180, 180),
  }));
}

export interface BloodDriveInput {
  title: string;
  description: string;
  organizerName: string | null;
  organizerPhone: string | null;
  location: string;
  latitude: number;
  longitude: number;
  hospitalId: string | null;
  startMs: number;
  endMs: number;
  bloodGroupsNeeded: string[];
  targetDonations: number;
  currentDonations: number;
}

const ID_RE = /^[A-Za-z0-9_-]{1,128}$/;

function millis(o: Obj, key: string, label: string): number {
  const v = o[key];
  const ms = typeof v === 'number' ? v : typeof v === 'string' ? Date.parse(v) : NaN;
  if (!Number.isFinite(ms)) throw new Error(`${label} is required.`);
  return ms;
}

/**
 * Blood drive payload. Dates are ISO strings or epoch millis; the drive must
 * end after it starts, last at most 14 days and start within a year.
 * [nowMs] guards against creating drives that already ended.
 */
export function validateBloodDrive(raw: unknown, nowMs: number): BloodDriveInput | string {
  if (raw == null || typeof raw !== 'object' || Array.isArray(raw)) return 'Invalid blood drive.';
  const o = raw as Obj;
  const allowed = [
    'title', 'description', 'organizerName', 'organizerPhone', 'location', 'latitude', 'longitude',
    'hospitalId', 'startDate', 'endDate', 'bloodGroupsNeeded', 'targetDonations', 'currentDonations',
  ];
  const extra = Object.keys(o).filter((k) => !allowed.includes(k));
  if (extra.length) return `Unexpected field: ${extra[0]}.`;
  return attempt(() => {
    const startMs = millis(o, 'startDate', 'Start time');
    const endMs = millis(o, 'endDate', 'End time');
    if (endMs <= startMs) throw new Error('The drive must end after it starts.');
    if (endMs - startMs > 14 * DAY_MS) throw new Error('A drive can last at most 14 days.');
    if (endMs < nowMs) throw new Error('The drive has already ended.');
    if (startMs > nowMs + 366 * DAY_MS) throw new Error('The drive must start within a year.');
    const groups = o.bloodGroupsNeeded ?? [];
    if (!Array.isArray(groups) || groups.some((g) => !(BLOOD_GROUPS as readonly unknown[]).includes(g))) {
      throw new Error('Choose valid blood groups.');
    }
    const target = o.targetDonations ?? 100;
    const current = o.currentDonations ?? 0;
    if (typeof target !== 'number' || !Number.isInteger(target) || target < 1 || target > 100000) {
      throw new Error('Target must be a whole number from 1.');
    }
    if (typeof current !== 'number' || !Number.isInteger(current) || current < 0 || current > 100000) {
      throw new Error('Donations so far must be a whole number.');
    }
    const hospitalId = o.hospitalId == null ? null : String(o.hospitalId);
    if (hospitalId != null && !ID_RE.test(hospitalId)) throw new Error('Invalid hospital.');
    return {
      title: str(o, 'title', 3, 120, 'Title'),
      description: str(o, 'description', 0, 1000, 'Description'),
      organizerName: str(o, 'organizerName', 0, 120, 'Organiser') || null,
      organizerPhone: phone(o, 'organizerPhone'),
      location: str(o, 'location', 2, 300, 'Location'),
      latitude: coord(o, 'latitude', -90, 90),
      longitude: coord(o, 'longitude', -180, 180),
      hospitalId,
      startMs,
      endMs,
      bloodGroupsNeeded: [...new Set(groups as string[])],
      targetDonations: target,
      currentDonations: current,
    };
  });
}
