import { NextResponse, type NextRequest } from "next/server";

export type AuthGuardOpts = {
  isAuthed: (req: NextRequest) => boolean | Promise<boolean>;
  loginPath?: string;
  matcher?: RegExp;
};

/**
 * Redirect unauthenticated requests to a login page. Wrap the middleware
 * with a matcher so it only fires on protected routes.
 */
export function authGuard(opts: AuthGuardOpts) {
  return async (req: NextRequest) => {
    if (opts.matcher && !opts.matcher.test(req.nextUrl.pathname)) return;
    const authed = await opts.isAuthed(req);
    if (authed) return;
    const login = opts.loginPath ?? "/login";
    const url = req.nextUrl.clone();
    url.pathname = login;
    url.searchParams.set("next", req.nextUrl.pathname);
    return NextResponse.redirect(url);
  };
}
