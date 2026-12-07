import { render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

import { SiteFooter } from "./site-footer";

describe("SiteFooter", () => {
  afterEach(() => {
    vi.unstubAllEnvs();
  });

  it("shows NEXT_PUBLIC_APP_VERSION", () => {
    vi.stubEnv("NEXT_PUBLIC_APP_VERSION", "1.2.3");

    render(<SiteFooter />);

    expect(screen.getByRole("contentinfo")).toHaveTextContent("v1.2.3");
  });

  it("shows nothing when no version or legal base was set at build time", () => {
    vi.stubEnv("NEXT_PUBLIC_APP_VERSION", undefined);
    vi.stubEnv("NEXT_PUBLIC_LEGAL_BASE_URL", undefined);

    render(<SiteFooter />);

    expect(screen.getByRole("contentinfo")).toBeEmptyDOMElement();
  });

  it("links the terms and privacy policy under NEXT_PUBLIC_LEGAL_BASE_URL", () => {
    vi.stubEnv("NEXT_PUBLIC_LEGAL_BASE_URL", "https://example.test/app");

    render(<SiteFooter />);

    expect(screen.getByRole("link", { name: "Terms of use" })).toHaveAttribute(
      "href",
      "https://example.test/app/terms",
    );
    expect(
      screen.getByRole("link", { name: "Privacy policy" }),
    ).toHaveAttribute("href", "https://example.test/app/privacy");
  });
});
