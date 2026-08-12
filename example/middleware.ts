import { chain, rateLimit, csrf, securityHeaders, logger, geoBlock } from "next-mw";

export const middleware = chain(
  securityHeaders(),
  logger(),
  rateLimit({ max: 60, windowMs: 60_000 }),
  csrf(),
  geoBlock({ blockCountries: ["RU", "IR", "KP"] }),
);

export const config = {
  matcher: ["/((?!_next/static|_next/image|favicon.ico).*)"],
};
