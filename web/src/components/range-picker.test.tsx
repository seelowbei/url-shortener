import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";

import { RangeLinks } from "./range-picker";

describe("RangeLinks", () => {
  it("links each range, leaving the default range off the URL", () => {
    render(<RangeLinks value="7d" basePath="/stats/abc" defaultRange="30d" />);

    expect(screen.getByRole("link", { name: "7 days" })).toHaveAttribute(
      "href",
      "/stats/abc?range=7d",
    );
    expect(screen.getByRole("link", { name: "30 days" })).toHaveAttribute(
      "href",
      "/stats/abc",
    );
    expect(screen.getByRole("link", { name: "90 days" })).toHaveAttribute(
      "href",
      "/stats/abc?range=90d",
    );
  });

  it("marks the current range", () => {
    render(<RangeLinks value="90d" basePath="/stats/abc" defaultRange="30d" />);

    expect(screen.getByRole("link", { name: "90 days" })).toHaveAttribute(
      "aria-current",
      "page",
    );
    expect(screen.getByRole("link", { name: "7 days" })).not.toHaveAttribute(
      "aria-current",
    );
  });
});
