/**
 * In-memory rate limiter: one API instance, so no Redis. Keys are IP + bucket.
 */
export interface Limit {
  max: number;
  windowMs: number;
}

export class RateLimiter {
  private hits = new Map<string, number[]>();

  check(key: string, limit: Limit): { ok: boolean; retryAfter: number } {
    const now = Date.now();
    const from = now - limit.windowMs;
    const arr = (this.hits.get(key) ?? []).filter((t) => t > from);
    if (arr.length >= limit.max) {
      const retryAfter = Math.ceil((arr[0]! + limit.windowMs - now) / 1000);
      this.hits.set(key, arr);
      return { ok: false, retryAfter: Math.max(1, retryAfter) };
    }
    arr.push(now);
    this.hits.set(key, arr);
    // opportunistic cleanup so the map cannot grow without bound
    if (this.hits.size > 5000) {
      for (const [k, v] of this.hits) {
        if (v.every((t) => t <= from)) this.hits.delete(k);
      }
    }
    return { ok: true, retryAfter: 0 };
  }
}

export const LIMITS = {
  login: { max: 5, windowMs: 15 * 60_000 },
  card: { max: 30, windowMs: 60_000 },
  ack: { max: 30, windowMs: 60_000 },
} as const;
