import { NextResponse, type NextRequest } from "next/server";

/**
 * Cookie-sticky A/B test assignment. First request gets a random bucket
 * (0..variants-1). Subsequent requests keep the same bucket via cookie.
 * Sets an "x-ab-variant" header for downstream code to read.
 */
export function abTest({ name, variants }: { name: string; variants: number }) {
  const cookieKey = `ab_${name}`;
  return (req: NextRequest) => {
    const existing = req.cookies.get(cookieKey)?.value;
    let bucket = existing !== undefined ? parseInt(existing, 10) : NaN;
    if (isNaN(bucket) || bucket < 0 || bucket >= variants) {
      bucket = Math.floor(Math.random() * variants);
    }
    const res = NextResponse.next();
    res.cookies.set(cookieKey, String(bucket), { path: "/", sameSite: "lax", maxAge: 60 * 60 * 24 * 30 });
    res.headers.set("x-ab-variant", `${name}=${bucket}`);
    return res;
  };
}
