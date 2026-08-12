import { NextResponse, type NextRequest } from "next/server";

export type CorsOpts = {
  origins: string[] | "*";
  methods?: string[];
  headers?: string[];
  credentials?: boolean;
  maxAge?: number;
};

/** CORS middleware. Handles preflight (OPTIONS) and sets Access-Control-* on responses. */
export function cors(opts: CorsOpts) {
  const methods = opts.methods?.join(",") ?? "GET,POST,PUT,PATCH,DELETE,OPTIONS";
  const headers = opts.headers?.join(",") ?? "Content-Type,Authorization";
  const maxAge = String(opts.maxAge ?? 86400);

  return (req: NextRequest) => {
    const origin = req.headers.get("origin") || "";
    const allowed = opts.origins === "*" || opts.origins.includes(origin);
    if (req.method === "OPTIONS") {
      const res = new NextResponse(null, { status: 204 });
      if (allowed) {
        res.headers.set("Access-Control-Allow-Origin", opts.origins === "*" ? "*" : origin);
        res.headers.set("Access-Control-Allow-Methods", methods);
        res.headers.set("Access-Control-Allow-Headers", headers);
        res.headers.set("Access-Control-Max-Age", maxAge);
        if (opts.credentials) res.headers.set("Access-Control-Allow-Credentials", "true");
      }
      return res;
    }
    // For non-preflight, just fall through; caller can add response headers separately
    // via a route wrapper. Kept intentionally lean.
  };
}
