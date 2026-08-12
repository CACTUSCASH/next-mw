import { NextResponse, type NextRequest } from "next/server";

/**
 * Adds sensible security headers by rewriting response headers. Since Next
 * middleware runs BEFORE the handler, we mutate the outgoing response via
 * NextResponse.next() + header setting.
 */
export function securityHeaders() {
  return (_req: NextRequest) => {
    const res = NextResponse.next();
    res.headers.set("X-Content-Type-Options", "nosniff");
    res.headers.set("X-Frame-Options", "DENY");
    res.headers.set("Referrer-Policy", "strict-origin-when-cross-origin");
    res.headers.set("Permissions-Policy", "camera=(), microphone=(), geolocation=()");
    res.headers.set("X-DNS-Prefetch-Control", "on");
    // Note: real CSP should be set per-app; this is a safe default.
    return res;
  };
}
