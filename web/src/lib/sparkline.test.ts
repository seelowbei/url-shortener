import { describe, expect, it } from "vitest";

import { sparklinePoints } from "./sparkline";

describe("sparklinePoints", () => {
  it("spreads values across the width and scales them to the height", () => {
    expect(sparklinePoints([0, 5, 10], 100, 50)).toBe("0,50 50,25 100,0");
  });

  it("draws a flat line along the bottom when every value is zero", () => {
    expect(sparklinePoints([0, 0], 100, 50)).toBe("0,50 100,50");
  });

  it("centers a single value", () => {
    expect(sparklinePoints([3], 100, 50)).toBe("50,0");
  });

  it("returns nothing for no values", () => {
    expect(sparklinePoints([], 100, 50)).toBe("");
  });
});
