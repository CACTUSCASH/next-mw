import type { NextRequest, NextResponse } from "next/server";

/**
 * Any next-mw middleware. Returns either NextResponse (to short-circuit)
 * or void/null/undefined to fall through to the next middleware / route.
 */
export type Middleware = (req: NextRequest) => NextResponse | Promise<NextResponse | void | null | undefined> | void | null | undefined;

/**
 * Chain multiple middlewares. First to return a NextResponse wins.
 */
export function chain(...mws: Middleware[]): Middleware {
  return async (req) => {
    for (const mw of mws) {
      const r = await mw(req);
      if (r) return r;
    }
  };
}

export function getClientIp(req: NextRequest): string {
  const xff = req.headers.get("x-forwarded-for");
  if (xff) return xff.split(",")[0].trim();
  const real = req.headers.get("x-real-ip");
  if (real) return real;
  return "unknown";
}
