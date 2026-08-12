import { NextResponse, type NextRequest } from "next/server";

/**
 * Block requests from listed country codes. Reads Vercel's `x-vercel-ip-country`
 * (or Cloudflare's `cf-ipcountry`, or a custom header via `countryHeader`).
 */
export function geoBlock({ blockCountries, countryHeader = "x-vercel-ip-country" }:
  { blockCountries: string[]; countryHeader?: string }) {
  const blocked = new Set(blockCountries.map((c) => c.toUpperCase()));
  return (req: NextRequest) => {
    const country = (req.headers.get(countryHeader) || "").toUpperCase();
    if (country && blocked.has(country)) {
      return new NextResponse("Blocked in your region", { status: 451 });
    }
  };
}
