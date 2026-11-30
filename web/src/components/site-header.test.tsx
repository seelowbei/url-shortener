import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";

import { SiteHeader } from "./site-header";

describe("SiteHeader", () => {
  it("links the logo to the home page", () => {
    render(<SiteHeader />);

    expect(screen.getByRole("link", { name: "cellow" })).toHaveAttribute(
      "href",
      "/",
    );
  });
});
