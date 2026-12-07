/** Port of lib/utils/geo_utils.dart. */
export const EARTH_RADIUS_KM = 6371.0088;

const rad = (deg: number) => (deg * Math.PI) / 180;

export function haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const dLat = rad(lat2 - lat1);
  const dLng = rad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLng / 2) ** 2;
  return EARTH_RADIUS_KM * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/** Rounds a coordinate for privacy (2 dp ≈ 1.1 km). Dart's roundToDouble rounds half away from zero. */
export function roundCoordinate(value: number, decimals = 2): number {
  const f = 10 ** decimals;
  const x = value * f;
  return (x < 0 ? -Math.round(-x) : Math.round(x)) / f;
}

export function isValidLatLng(lat: unknown, lng: unknown): boolean {
  return (
    typeof lat === 'number' &&
    typeof lng === 'number' &&
    Number.isFinite(lat) &&
    Number.isFinite(lng) &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180
  );
}

export function distanceOrNull(lat1: unknown, lng1: unknown, lat2: unknown, lng2: unknown): number | null {
  if (!isValidLatLng(lat1, lng1) || !isValidLatLng(lat2, lng2)) return null;
  return haversineKm(lat1 as number, lng1 as number, lat2 as number, lng2 as number);
}

/** Spec 6.4: discovery/matching starts at 5 km and can widen up to 1,000 km. */
export const MIN_RADIUS_KM = 5;
export const MAX_RADIUS_KM = 1000;

/** Spec 6.4: matching is limited to Pakistan (simple bounding box). */
export const PAKISTAN_BOUNDS = { minLat: 23.5, maxLat: 37.2, minLng: 60.8, maxLng: 77.9 } as const;

export const OUTSIDE_PAKISTAN = 'Blood Connect works inside Pakistan only. Choose a location in Pakistan.';

export function isInPakistan(lat: unknown, lng: unknown): boolean {
  if (!isValidLatLng(lat, lng)) return false;
  const b = PAKISTAN_BOUNDS;
  const la = lat as number;
  const ln = lng as number;
  return la >= b.minLat && la <= b.maxLat && ln >= b.minLng && ln <= b.maxLng;
}

/** Clamps a requested radius into [MIN_RADIUS_KM, MAX_RADIUS_KM]. */
export function clampRadiusKm(km: number): number {
  if (!Number.isFinite(km)) return MIN_RADIUS_KM;
  return Math.min(MAX_RADIUS_KM, Math.max(MIN_RADIUS_KM, km));
}
