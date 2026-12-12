/**
 * In-memory rate limiter: one API instance, so no Redis. Keys are IP + bucket.
 */
export interface Limit {
  max: number;
  windowMs: number;
}

export class RateLimiter {
  private hits = new Map<string, number[]>();

  private recent(key: string, limit: Limit, now: number): number[] {
    const arr = (this.hits.get(key) ?? []).filter((t) => t > now - limit.windowMs);
    this.hits.set(key, arr);
    return arr;
  }

  /** Count this request and tell whether it is still within the limit. */
  check(key: string, limit: Limit): { ok: boolean; retryAfter: number } {
    const verdict = this.peek(key, limit);
    if (verdict.ok) this.record(key);
    return verdict;
  }

  /** Tell whether the key is within the limit, without counting this request. */
  peek(key: string, limit: Limit): { ok: boolean; retryAfter: number } {
    const now = Date.now();
    const arr = this.recent(key, limit, now);
    if (arr.length >= limit.max) {
      const retryAfter = Math.ceil((arr[0]! + limit.windowMs - now) / 1000);
      return { ok: false, retryAfter: Math.max(1, retryAfter) };
    }
    return { ok: true, retryAfter: 0 };
  }

  /** Count one event for the key (for login: only failed attempts are counted). */
  record(key: string): void {
    const now = Date.now();
    const arr = this.hits.get(key) ?? [];
    arr.push(now);
    this.hits.set(key, arr);
    // opportunistic cleanup so the map cannot grow without bound
    if (this.hits.size > 5000) {
      for (const [k, v] of this.hits) {
        if (v.every((t) => t <= now - 60 * 60_000)) this.hits.delete(k);
      }
    }
  }
}

export const LIMITS = {
  login: { max: 5, windowMs: 15 * 60_000 },   // failed attempts only
  card: { max: 30, windowMs: 60_000 },
  ack: { max: 30, windowMs: 60_000 },
} as const;
