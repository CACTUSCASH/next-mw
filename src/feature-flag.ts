import { NextResponse, type NextRequest } from "next/server";

export type Flags = Record<string, boolean | ((req: NextRequest) => boolean)>;

/**
 * Feature-flag gate on paths. If a flag key matches the path prefix and
 * the flag is off, return 404. Useful for hiding in-progress routes in prod.
 */
export function featureFlag(flags: Flags) {
  return (req: NextRequest) => {
    for (const [path, flag] of Object.entries(flags)) {
      if (!req.nextUrl.pathname.startsWith(path)) continue;
      const on = typeof flag === "function" ? flag(req) : flag;
      if (!on) return new NextResponse("Not Found", { status: 404 });
    }
  };
}
