import { NextResponse, type NextRequest } from "next/server";
import { getClientIp } from "./types.js";

/**
 * Allow only requests from listed IPs. Useful for admin routes.
 * Supports exact IP match; extend to CIDR if needed.
 */
export function ipAllowlist(ips: string[]) {
  const allow = new Set(ips);
  return (req: NextRequest) => {
    const ip = getClientIp(req);
    if (!allow.has(ip)) return new NextResponse("Forbidden", { status: 403 });
  };
}
