import { NextResponse, type NextRequest } from "next/server";

import { isAppPath, loginPath } from "@/lib/auth-redirect";

const SESSION_COOKIES = ["__Host-session_id", "session_id"];

export const config = {
  matcher: [
    "/:prefix([aA][pP][iI])/:path*",
    "/dashboard/:path*",
    "/links/:path+",
    "/account",
  ],
};

function requireSessionCookie(request: NextRequest) {
  if (SESSION_COOKIES.some((name) => request.cookies.has(name))) {
    return NextResponse.next();
  }
  const { pathname, search } = request.nextUrl;
  return NextResponse.redirect(
    new URL(loginPath(`${pathname}${search}`), request.url),
  );
}

function forwardClientIp(request: NextRequest) {
  const headers = new Headers(request.headers);
  headers.delete("x-client-ip");
  headers.delete("x-proxy-token");

  const token = process.env.API_PROXY_TOKEN;
  const clientIp = headers.get("x-forwarded-for")?.split(",")[0].trim();

  if (token && clientIp) {
    headers.set("x-client-ip", clientIp);
    headers.set("x-proxy-token", token);
  }

  return NextResponse.next({ request: { headers } });
}

export function proxy(request: NextRequest) {
  if (isAppPath(request.nextUrl.pathname)) {
    return requireSessionCookie(request);
  }
  return forwardClientIp(request);
}
