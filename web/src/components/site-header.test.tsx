import { screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";

import { renderWithQuery } from "@/test/render";

import { SiteHeader } from "./site-header";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ replace: vi.fn() }),
  usePathname: () => "/",
}));

describe("SiteHeader", () => {
  it("links the logo to the home page", () => {
    renderWithQuery(<SiteHeader />);

    expect(screen.getByRole("link", { name: "cellow" })).toHaveAttribute(
      "href",
      "/",
    );
  });
});
