import { NextResponse, type NextRequest } from "next/server";
import { getClientIp } from "./types.js";

/**
 * Structured JSON request logging. Emits one JSON line per request to
 * stdout — plays nicely with Vercel logs / any log aggregator.
 */
export function logger(sink: (line: string) => void = (l) => console.log(l)) {
  return (req: NextRequest) => {
    const now = new Date().toISOString();
    sink(JSON.stringify({
      t: now,
      method: req.method,
      path: req.nextUrl.pathname,
      ip: getClientIp(req),
      ua: req.headers.get("user-agent"),
      ref: req.headers.get("referer"),
    }));
  };
}
