import { NextResponse, type NextRequest } from "next/server";

const UNSAFE = new Set(["POST", "PUT", "PATCH", "DELETE"]);

/**
 * Origin-header CSRF check. Compares Origin (or Referer) against the
 * request URL's host. Rejects unsafe verbs from cross-origin sources.
 */
export function csrf() {
  return (req: NextRequest) => {
    if (!UNSAFE.has(req.method)) return;
    const origin = req.headers.get("origin") || req.headers.get("referer");
    if (!origin) return new NextResponse("CSRF: missing origin", { status: 403 });
    try {
      const originHost = new URL(origin).host;
      if (originHost !== req.nextUrl.host) {
        return new NextResponse("CSRF: origin mismatch", { status: 403 });
      }
    } catch {
      return new NextResponse("CSRF: bad origin", { status: 403 });
    }
  };
}
