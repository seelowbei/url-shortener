import { unstable_doesMiddlewareMatch } from "next/experimental/testing/server";
import { NextRequest } from "next/server";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { config, proxy } from "./proxy";

function forwardedHeaders(headers: Record<string, string>) {
  const request = new NextRequest("https://console.example.com/api/links", {
    headers,
  });
  const response = proxy(request);
  const overridden = response.headers.get("x-middleware-override-headers");
  const names = overridden ? overridden.split(",") : [];

  return new Headers(
    Object.fromEntries(
      names.map((name) => [
        name,
        response.headers.get(`x-middleware-request-${name}`) ?? "",
      ]),
    ),
  );
}

describe("proxy", () => {
  beforeEach(() => {
    vi.stubEnv("API_PROXY_TOKEN", "test-proxy-token");
  });

  afterEach(() => {
    vi.unstubAllEnvs();
  });

  it("forwards the visitor's IP and the token", () => {
    const headers = forwardedHeaders({ "x-forwarded-for": "203.0.113.7" });

    expect(headers.get("x-client-ip")).toBe("203.0.113.7");
    expect(headers.get("x-proxy-token")).toBe("test-proxy-token");
  });

  it("uses the first of several x-forwarded-for entries", () => {
    const headers = forwardedHeaders({
      "x-forwarded-for": " 203.0.113.7 , 198.51.100.1",
    });

    expect(headers.get("x-client-ip")).toBe("203.0.113.7");
  });

  it("replaces copies sent by the visitor", () => {
    const headers = forwardedHeaders({
      "x-forwarded-for": "203.0.113.7",
      "x-client-ip": "192.0.2.1",
      "x-proxy-token": "spoofed",
    });

    expect(headers.get("x-client-ip")).toBe("203.0.113.7");
    expect(headers.get("x-proxy-token")).toBe("test-proxy-token");
  });

  it("keeps the other request headers", () => {
    const headers = forwardedHeaders({
      "x-forwarded-for": "203.0.113.7",
      origin: "https://console.example.com",
      cookie: "session_id=abc",
    });

    expect(headers.get("origin")).toBe("https://console.example.com");
    expect(headers.get("cookie")).toBe("session_id=abc");
  });

  it.each([undefined, ""])(
    "removes both headers with the token %j",
    (token) => {
      vi.stubEnv("API_PROXY_TOKEN", token);

      const headers = forwardedHeaders({
        "x-forwarded-for": "203.0.113.7",
        "x-client-ip": "192.0.2.1",
        "x-proxy-token": "spoofed",
      });

      expect(headers.has("x-client-ip")).toBe(false);
      expect(headers.has("x-proxy-token")).toBe(false);
    },
  );

  it.each([undefined, "", " ", ", 198.51.100.1"])(
    "removes both headers with x-forwarded-for %j",
    (forwardedFor) => {
      const headers = forwardedHeaders({
        ...(forwardedFor !== undefined && { "x-forwarded-for": forwardedFor }),
        "x-client-ip": "192.0.2.1",
        "x-proxy-token": "spoofed",
      });

      expect(headers.has("x-client-ip")).toBe(false);
      expect(headers.has("x-proxy-token")).toBe(false);
    },
  );
});

describe("matcher", () => {
  it.each([
    "/api",
    "/api/links",
    "/API/links",
    "/Api/links",
    "/aPi/links/abc",
    "/api/links?x=1",
  ])("covers %s", (url) => {
    expect(unstable_doesMiddlewareMatch({ config, url })).toBe(true);
  });

  it.each(["/", "/apix", "/apix/links", "/x/api"])(
    "doesn't cover %s",
    (url) => {
      expect(unstable_doesMiddlewareMatch({ config, url })).toBe(false);
    },
  );
});

describe("session check on (app) routes", () => {
  function run(url: string, cookie?: string) {
    const request = new NextRequest(`https://console.example.com${url}`, {
      headers: cookie ? { cookie } : {},
    });
    return proxy(request);
  }

  it.each([
    "/dashboard",
    "/dashboard/settings",
    "/links/abc",
    "/links/api/x",
    "/account",
  ])("covers %s", (url) => {
    expect(unstable_doesMiddlewareMatch({ config, url })).toBe(true);
  });

  it.each([
    "/login",
    "/signup",
    "/links",
    "/dashboards",
    "/stats/abc",
    "/accounts",
  ])("doesn't cover %s", (url) => {
    expect(unstable_doesMiddlewareMatch({ config, url })).toBe(false);
  });

  it.each([
    ["/dashboard", "/login?next=%2Fdashboard"],
    ["/dashboard?page=2", "/login?next=%2Fdashboard%3Fpage%3D2"],
    ["/links/abc?range=30d", "/login?next=%2Flinks%2Fabc%3Frange%3D30d"],
    ["/account", "/login?next=%2Faccount"],
  ])("redirects %s without a session cookie to %s", (url, location) => {
    const response = run(url, "other=1; Host-session_id=x");

    expect(response.status).toBe(307);
    expect(response.headers.get("location")).toBe(
      `https://console.example.com${location}`,
    );
  });

  it.each([
    "__Host-session_id=token",
    "session_id=token",
    "a=1; session_id=token",
  ])("lets the request through with %s", (cookie) => {
    const response = run("/dashboard", cookie);

    expect(response.headers.get("location")).toBeNull();
    expect(response.headers.get("x-middleware-next")).toBe("1");
  });

  it("doesn't forward the visitor's IP on page requests", () => {
    vi.stubEnv("API_PROXY_TOKEN", "test-proxy-token");
    const request = new NextRequest("https://console.example.com/dashboard", {
      headers: { cookie: "session_id=x", "x-forwarded-for": "203.0.113.7" },
    });

    const response = proxy(request);

    expect(response.headers.get("x-middleware-override-headers")).toBeNull();
    vi.unstubAllEnvs();
  });
});
