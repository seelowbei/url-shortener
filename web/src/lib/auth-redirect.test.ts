import { describe, expect, it } from "vitest";

import { isAppPath, loginPath, safeNextPath } from "./auth-redirect";

describe("isAppPath", () => {
  it.each([
    "/links",
    "/links/",
    "/links/aZ3kP9q",
    "/links/aZ3kP9q/edit",
    "/account",
  ])("is true for %s", (path) => {
    expect(isAppPath(path)).toBe(true);
  });

  it.each([
    "/",
    "/login",
    "/signup",
    "/stats/aZ3kP9q",
    "/dashboard",
    "/linksy/x",
    "/accounts",
    "/account/x",
  ])("is false for %s", (path) => {
    expect(isAppPath(path)).toBe(false);
  });
});

describe("safeNextPath", () => {
  it.each([
    ["/links", "/links"],
    ["/links/abc?range=30d", "/links/abc?range=30d"],
    ["/links?page=2#top", "/links?page=2#top"],
    ["/a/../links", "/links"],
  ])("accepts %s", (value, expected) => {
    expect(safeNextPath(value)).toBe(expected);
  });

  it.each([
    null,
    undefined,
    "",
    "links",
    "https://evil.example/",
    "//evil.example/",
    "/\\evil.example/",
    "/\tevil",
    "\n/links",
    "javascript:alert(1)",
  ])("rejects %j", (value) => {
    expect(safeNextPath(value)).toBeNull();
  });
});

describe("loginPath", () => {
  it("encodes the current path as next", () => {
    expect(loginPath("/links/abc?range=30d")).toBe(
      "/login?next=%2Flinks%2Fabc%3Frange%3D30d",
    );
  });

  it("drops an unsafe next", () => {
    expect(loginPath("//evil.example/")).toBe("/login");
  });
});
