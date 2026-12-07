import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";

import NotFound from "./not-found";

describe("NotFound", () => {
  it("explains the page is missing and links back into the app", () => {
    render(<NotFound />);

    expect(
      screen.getByRole("heading", { level: 1, name: "Page not found" }),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("link", { name: "Shorten a link" }),
    ).toHaveAttribute("href", "/");
    expect(screen.getByRole("link", { name: "Your links" })).toHaveAttribute(
      "href",
      "/dashboard",
    );
  });
});
