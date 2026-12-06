/**
 * Response-rate and timing analytics (spec 6.10) — pure, unit-tested.
 * Inputs: requests created in the range (createdAt, fulfilledAt, status) and
 * the earliest commitment acceptedAt per request.
 */
export const RESPONSE_URGENCIES = ['critical', 'urgent', 'normal', 'low'] as const;

export interface ResponseRow {
  id: string;
  urgency?: unknown;
  bloodGroup?: unknown;
  status?: unknown;
  createdAtMs: number | null;
  fulfilledAtMs: number | null;
}

export interface ResponseStats {
  requests: number;
  /** Requests with ≥1 donor acceptance. */
  withAcceptance: number;
  /** withAcceptance / requests (0..1, 3 dp), null when no requests. */
  responseRate: number | null;
  avgMinutesToFirstAcceptance: number | null;
  medianMinutesToFirstAcceptance: number | null;
  fulfilled: number;
  /** fulfilled / requests (0..1, 3 dp), null when no requests. */
  fulfilmentRate: number | null;
  avgMinutesToFulfilment: number | null;
  medianMinutesToFulfilment: number | null;
}

export function median(xs: number[]): number | null {
  if (xs.length === 0) return null;
  const s = [...xs].sort((a, b) => a - b);
  const m = s.length >> 1;
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
}

function avg(xs: number[]): number | null {
  return xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : null;
}

const r1 = (v: number | null) => (v === null ? null : Math.round(v * 10) / 10);
const r3 = (v: number | null) => (v === null ? null : Math.round(v * 1000) / 1000);
const MIN_MS = 60_000;

function stats(rows: ResponseRow[], firstAccept: Map<string, number>): ResponseStats {
  const toAccept: number[] = [];
  const toFulfil: number[] = [];
  let withAcceptance = 0;
  let fulfilled = 0;
  for (const r of rows) {
    const a = firstAccept.get(r.id);
    if (a !== undefined) {
      withAcceptance++;
      if (r.createdAtMs !== null && a >= r.createdAtMs) toAccept.push((a - r.createdAtMs) / MIN_MS);
    }
    if (r.status === 'fulfilled') {
      fulfilled++;
      if (r.createdAtMs !== null && r.fulfilledAtMs !== null && r.fulfilledAtMs >= r.createdAtMs) {
        toFulfil.push((r.fulfilledAtMs - r.createdAtMs) / MIN_MS);
      }
    }
  }
  const n = rows.length;
  return {
    requests: n,
    withAcceptance,
    responseRate: n ? r3(withAcceptance / n) : null,
    avgMinutesToFirstAcceptance: r1(avg(toAccept)),
    medianMinutesToFirstAcceptance: r1(median(toAccept)),
    fulfilled,
    fulfilmentRate: n ? r3(fulfilled / n) : null,
    avgMinutesToFulfilment: r1(avg(toFulfil)),
    medianMinutesToFulfilment: r1(median(toFulfil)),
  };
}

/** Earliest acceptedAt (ms) per requestId. */
export function firstAcceptances(rows: { requestId: unknown; acceptedAtMs: number | null }[]): Map<string, number> {
  const m = new Map<string, number>();
  for (const c of rows) {
    if (typeof c.requestId !== 'string' || c.acceptedAtMs === null) continue;
    const prev = m.get(c.requestId);
    if (prev === undefined || c.acceptedAtMs < prev) m.set(c.requestId, c.acceptedAtMs);
  }
  return m;
}

export function summarizeResponse(
  rows: ResponseRow[],
  firstAccept: Map<string, number>,
  bloodGroup: string | null,
): { overall: ResponseStats; byUrgency: Record<string, ResponseStats> } {
  const kept = bloodGroup ? rows.filter((r) => r.bloodGroup === bloodGroup) : rows;
  const byUrgency: Record<string, ResponseStats> = {};
  for (const u of RESPONSE_URGENCIES) {
    byUrgency[u] = stats(
      kept.filter((r) => (typeof r.urgency === 'string' ? r.urgency : 'normal') === u),
      firstAccept,
    );
  }
  return { overall: stats(kept, firstAccept), byUrgency };
}
