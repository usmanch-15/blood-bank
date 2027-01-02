/**
 * Read-through short-TTL cache for non-sensitive public catalog reads (e.g., active awareness banners).
 * - Uses external Upstash Redis REST when UPSTASH_REDIS_REST_URL and UPSTASH_REDIS_REST_TOKEN
 *   are provisioned in Worker secrets.
 * - Automatically falls back to a bounded per-isolate memory cache when Redis is not configured.
 */
const MAX_LOCAL_KEYS = 200;
const REDIS_TIMEOUT_MS = 1500;

function cloneValue(value) {
  if (value == null || typeof value !== 'object') return value;
  if (typeof structuredClone === 'function') return structuredClone(value);
  return JSON.parse(JSON.stringify(value));
}

export class EdgeCache {
  constructor() {
    this.local = new Map();
  }

  static hasExternalRedis(env) {
    return Boolean(
      String(env?.UPSTASH_REDIS_REST_URL || '').trim()
      && String(env?.UPSTASH_REDIS_REST_TOKEN || '').trim(),
    );
  }

  async get(key, env = {}, fetchImpl = fetch) {
    if (EdgeCache.hasExternalRedis(env)) {
      try {
        const url = `${String(env.UPSTASH_REDIS_REST_URL).replace(/\/$/, '')}/get/${encodeURIComponent(key)}`;
        const res = await fetchImpl(url, {
          headers: { authorization: `Bearer ${env.UPSTASH_REDIS_REST_TOKEN}` },
          signal: typeof AbortSignal?.timeout === 'function' ? AbortSignal.timeout(REDIS_TIMEOUT_MS) : undefined,
        });
        if (res.ok) {
          const payload = await res.json();
          if (typeof payload?.result === 'string') return JSON.parse(payload.result);
        }
      } catch (_) {
        // Fall through to local cache / loader cleanly on Redis timeout/outage.
      }
    }
    const entry = this.local.get(key);
    if (!entry) return null;
    if (Date.now() > entry.expiresAt) {
      this.local.delete(key);
      return null;
    }
    return cloneValue(entry.value);
  }

  async set(key, value, ttlSeconds = 30, env = {}, fetchImpl = fetch) {
    const ttl = Math.max(1, ttlSeconds);
    const cloned = cloneValue(value);
    if (this.local.size >= MAX_LOCAL_KEYS) {
      const oldestKey = this.local.keys().next().value;
      if (oldestKey !== undefined) this.local.delete(oldestKey);
    }
    this.local.set(key, {
      value: cloned,
      expiresAt: Date.now() + ttl * 1000,
    });
    if (EdgeCache.hasExternalRedis(env)) {
      try {
        const base = String(env.UPSTASH_REDIS_REST_URL).replace(/\/$/, '');
        await fetchImpl(base, {
          method: 'POST',
          headers: {
            authorization: `Bearer ${env.UPSTASH_REDIS_REST_TOKEN}`,
            'content-type': 'application/json',
          },
          body: JSON.stringify(['SETEX', key, ttl, JSON.stringify(cloned)]),
          signal: typeof AbortSignal?.timeout === 'function' ? AbortSignal.timeout(REDIS_TIMEOUT_MS) : undefined,
        });
      } catch (_) {
        // Isolate memory still holds short-TTL entry; external failure stays non-fatal.
      }
    }
  }

  async del(key, env = {}, fetchImpl = fetch) {
    this.local.delete(key);
    if (EdgeCache.hasExternalRedis(env)) {
      try {
        const base = String(env.UPSTASH_REDIS_REST_URL).replace(/\/$/, '');
        await fetchImpl(`${base}/del/${encodeURIComponent(key)}`, {
          method: 'POST',
          headers: { authorization: `Bearer ${env.UPSTASH_REDIS_REST_TOKEN}` },
          signal: typeof AbortSignal?.timeout === 'function' ? AbortSignal.timeout(REDIS_TIMEOUT_MS) : undefined,
        });
      } catch (_) {
        // Ignore Redis delete failures.
      }
    }
  }
}

export const sharedEdgeCache = new EdgeCache();
