import { NextResponse, type NextRequest } from "next/server";
import { getClientIp } from "./types.js";

const buckets = new Map<string, number[]>();

export type RateLimitOpts = { max: number; windowMs: number; keyBy?: (req: NextRequest) => string };

/** Sliding-window rate limiter, per client IP by default. In-memory (single-node). */
export function rateLimit(opts: RateLimitOpts) {
  const keyFn = opts.keyBy ?? getClientIp;
  return (req: NextRequest) => {
    const key = keyFn(req);
    const now = Date.now();
    const cutoff = now - opts.windowMs;
    const hits = (buckets.get(key) || []).filter((t) => t > cutoff);
    hits.push(now);
    buckets.set(key, hits);
    if (buckets.size > 20000) {
      // GC old buckets
      for (const [k, arr] of buckets) {
        const kept = arr.filter((t) => t > cutoff);
        if (kept.length === 0) buckets.delete(k); else buckets.set(k, kept);
      }
    }
    if (hits.length > opts.max) {
      return new NextResponse("Too Many Requests", {
        status: 429,
        headers: { "Retry-After": String(Math.ceil(opts.windowMs / 1000)) },
      });
    }
  };
}
