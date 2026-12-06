import { Timestamp, GeoPoint, DocumentReference } from 'firebase-admin/firestore';

/**
 * Makes a Firestore value safe for a callable response: Timestamps become ISO
 * strings (the Dart models' parseDate accepts them), GeoPoints {lat,lng}.
 */
export function toPlain(v: unknown): unknown {
  if (v == null) return null;
  if (v instanceof Timestamp) return v.toDate().toISOString();
  if (v instanceof Date) return v.toISOString();
  if (v instanceof GeoPoint) return { lat: v.latitude, lng: v.longitude };
  if (v instanceof DocumentReference) return v.path;
  if (Array.isArray(v)) return v.map(toPlain);
  if (typeof v === 'object') {
    const out: Record<string, unknown> = {};
    for (const [k, x] of Object.entries(v as Record<string, unknown>)) out[k] = toPlain(x);
    return out;
  }
  return v;
}
