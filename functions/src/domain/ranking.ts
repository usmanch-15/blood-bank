/** Port of lib/utils/donor_ranking.dart: score = urgencyWeight × 100 − distanceKm. */
export const URGENCIES = ['critical', 'urgent', 'normal', 'low'] as const;
export type Urgency = (typeof URGENCIES)[number];

const WEIGHTS: Record<Urgency, number> = { critical: 4, urgent: 3, normal: 2, low: 1 };

/** Tolerant parse matching enums.dart Urgency.parse (unknown -> normal). */
export function parseUrgency(raw: unknown): Urgency {
  const s = String(raw ?? '').trim().toLowerCase().replace(/[\s-]+/g, '_');
  switch (s) {
    case 'critical':
    case 'emergency':
    case 'life_threatening':
    case 'sos':
      return 'critical';
    case 'urgent':
    case 'high':
      return 'urgent';
    case 'low':
      return 'low';
    default:
      return 'normal';
  }
}

export function urgencyWeight(u: Urgency): number {
  return WEIGHTS[u];
}

export function score(urgency: Urgency, distanceKm: number): number {
  return WEIGHTS[urgency] * 100 - distanceKm;
}

/** Stable sort by score desc, then distance asc, then original order. */
export function rank<T>(items: T[], urgencyOf: (t: T) => Urgency, distanceKmOf: (t: T) => number): T[] {
  return items
    .map((value, index) => ({ value, index }))
    .sort((a, b) => {
      const da = distanceKmOf(a.value);
      const db = distanceKmOf(b.value);
      const c = score(urgencyOf(b.value), db) - score(urgencyOf(a.value), da);
      if (c !== 0) return c;
      if (da !== db) return da - db;
      return a.index - b.index;
    })
    .map((e) => e.value);
}

/** Rounds a distance for display (2 dp). */
export function round2(x: number): number {
  return Math.round(x * 100) / 100;
}
