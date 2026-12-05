/**
 * Red-cell blood compatibility. Exact port of lib/utils/blood_compatibility.dart
 * (docs/DATA_CONTRACT.md "Business rules"). Pure; no Firebase imports.
 */
export const BLOOD_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'] as const;
export type BloodGroup = (typeof BLOOD_GROUPS)[number];

/** patient group -> donor groups the patient can receive from. */
const RECEIVE_FROM: Record<BloodGroup, readonly BloodGroup[]> = {
  'A+': ['A+', 'A-', 'O+', 'O-'],
  'A-': ['A-', 'O-'],
  'B+': ['B+', 'B-', 'O+', 'O-'],
  'B-': ['B-', 'O-'],
  'AB+': ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'],
  'AB-': ['A-', 'B-', 'AB-', 'O-'],
  'O+': ['O+', 'O-'],
  'O-': ['O-'],
};

/** Normalises ' ab+ ', 'O pos', 'A negative', 'B−'. Null if not one of the 8 groups. */
export function normalizeBloodGroup(raw: unknown): BloodGroup | null {
  if (typeof raw !== 'string') return null;
  const s = raw
    .trim()
    .toUpperCase()
    .replace(/ /g, '')
    .replace(/−/g, '-')
    .replace(/POSITIVE/g, '+')
    .replace(/NEGATIVE/g, '-')
    .replace(/POS/g, '+')
    .replace(/NEG/g, '-')
    .replace(/VE/g, '');
  return (BLOOD_GROUPS as readonly string[]).includes(s) ? (s as BloodGroup) : null;
}

export function isBloodGroup(v: unknown): v is BloodGroup {
  return typeof v === 'string' && (BLOOD_GROUPS as readonly string[]).includes(v);
}

/** Donor groups that a patient of [patientGroup] can safely receive from. */
export function compatibleDonorGroups(patientGroup: unknown): BloodGroup[] {
  const p = normalizeBloodGroup(patientGroup);
  return p ? [...RECEIVE_FROM[p]] : [];
}

/** Patient groups that a donor of [donorGroup] can give to. */
export function canDonateTo(donorGroup: unknown): BloodGroup[] {
  const d = normalizeBloodGroup(donorGroup);
  if (!d) return [];
  return BLOOD_GROUPS.filter((p) => RECEIVE_FROM[p].includes(d));
}

export function isCompatible(donorGroup: unknown, patientGroup: unknown): boolean {
  const d = normalizeBloodGroup(donorGroup);
  const p = normalizeBloodGroup(patientGroup);
  if (!d || !p) return false;
  return RECEIVE_FROM[p].includes(d);
}
