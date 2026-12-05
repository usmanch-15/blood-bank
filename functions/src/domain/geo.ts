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
