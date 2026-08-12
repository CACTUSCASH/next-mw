# next-mw

Ten production-ready Next.js middlewares in one package. Compose them with `chain()`. Zero dependencies beyond `next/server`. MIT.

```bash
npm install next-mw
```

## What's included

| Middleware         | What it does                                              |
|--------------------|-----------------------------------------------------------|
| `rateLimit`        | Sliding-window rate limit per client IP (in-memory)       |
| `csrf`             | Origin-header CSRF check on POST/PUT/PATCH/DELETE         |
| `cors`             | Preflight handling + Access-Control-* headers             |
| `securityHeaders`  | X-Frame-Options, Referrer-Policy, Permissions-Policy, etc |
| `logger`           | Structured JSON request log (one line per request)        |
| `featureFlag`      | 404 unlisted routes when a flag is off                    |
| `abTest`           | Cookie-sticky bucket assignment + x-ab-variant header     |
| `authGuard`        | Redirect unauthed requests to /login                      |
| `ipAllowlist`      | Block all except listed IPs (admin-route protection)      |
| `geoBlock`         | Reject requests from listed country codes                 |

## Usage

Middleware.ts at your project root:

```ts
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
```

`chain()` runs each middleware in order. The first to return a `NextResponse` short-circuits — anything else falls through to your handler.

## Design notes

- **In-memory rate limiter.** Single-node only. For horizontally-scaled apps, swap the internal `Map` for Upstash Redis — API stays the same.
- **CSRF is Origin-header based.** No token machinery; leverages what browsers already send. Rejects unsafe verbs from cross-origin sources.
- **Nothing writes to disk.** Everything lives in RAM. Restarts reset the rate-limit buckets, A/B assignments (unless cookie survives), and feature-flag state.
- **All middlewares are `~50 lines`.** Read the source, adapt to your stack, or copy the ones you want.

## Author

Sa'ood Williams — Security+ / PenTest+ / CASP+ · [github.com/CACTUSCASH](https://github.com/CACTUSCASH) · Available for contract.

## Licence

MIT.
