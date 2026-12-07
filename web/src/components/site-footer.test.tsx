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

  it("shows no version when none was set at build time", () => {
    vi.stubEnv("NEXT_PUBLIC_APP_VERSION", undefined);

    render(<SiteFooter />);

    expect(screen.getByRole("contentinfo")).not.toHaveTextContent(/v\d/);
  });

  it("links the terms and privacy policy hosted on cellow.space in production", () => {
    render(<SiteFooter appEnv="production" />);

    expect(screen.getByRole("link", { name: "Terms of use" })).toHaveAttribute(
      "href",
      "https://cellow.space/url-shortener/terms",
    );
    expect(
      screen.getByRole("link", { name: "Privacy policy" }),
    ).toHaveAttribute("href", "https://cellow.space/url-shortener/privacy");
  });

  it("links the staging copies outside production", () => {
    render(<SiteFooter appEnv="staging" />);

    expect(screen.getByRole("link", { name: "Terms of use" })).toHaveAttribute(
      "href",
      "https://main-staging.cellow.space/url-shortener/terms",
    );
    expect(
      screen.getByRole("link", { name: "Privacy policy" }),
    ).toHaveAttribute(
      "href",
      "https://main-staging.cellow.space/url-shortener/privacy",
    );
  });
});
