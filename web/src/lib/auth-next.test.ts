import { describe, expect, it } from "vitest";

import { nextParam, withNext } from "./auth-next";

describe("nextParam", () => {
  it.each([
    ["/links", "/links"],
    ["/links/abc?range=7d", "/links/abc?range=7d"],
    [["/links", "/other"], "/links"],
  ])("keeps %j", (value, expected) => {
    expect(nextParam(value)).toBe(expected);
  });

  it.each([
    undefined,
    "",
    "//evil.example",
    "https://evil.example/",
    "/\\evil.example",
    "/login",
    "/login?next=%2Flinks",
    "/signup",
  ])("drops %j", (value) => {
    expect(nextParam(value)).toBeNull();
  });
});

describe("withNext", () => {
  it("adds an encoded next", () => {
    expect(withNext("/signup", "/links?page=2")).toBe(
      "/signup?next=%2Flinks%3Fpage%3D2",
    );
  });

  it("leaves the path alone without next", () => {
    expect(withNext("/login", null)).toBe("/login");
  });
});
