import { describe, expect, it } from "vitest";

import { nextParam, withNext } from "./auth-next";

describe("nextParam", () => {
  it.each([
    ["/dashboard", "/dashboard"],
    ["/links/abc?range=7d", "/links/abc?range=7d"],
    [["/dashboard", "/other"], "/dashboard"],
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
    "/login?next=%2Fdashboard",
    "/signup",
  ])("drops %j", (value) => {
    expect(nextParam(value)).toBeNull();
  });
});

describe("withNext", () => {
  it("adds an encoded next", () => {
    expect(withNext("/signup", "/dashboard?page=2")).toBe(
      "/signup?next=%2Fdashboard%3Fpage%3D2",
    );
  });

  it("leaves the path alone without next", () => {
    expect(withNext("/login", null)).toBe("/login");
  });
});
