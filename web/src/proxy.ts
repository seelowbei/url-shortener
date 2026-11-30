import { NextResponse, type NextRequest } from "next/server";

export const config = { matcher: "/:prefix([aA][pP][iI])/:path*" };

export function proxy(request: NextRequest) {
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
