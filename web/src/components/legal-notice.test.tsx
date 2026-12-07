import { render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

import { LegalNotice } from "./legal-notice";

describe("LegalNotice", () => {
  afterEach(() => {
    vi.unstubAllEnvs();
  });

  it("asks for agreement to the hosted terms and privacy policy", () => {
    vi.stubEnv("NEXT_PUBLIC_LEGAL_BASE_URL", "https://example.test/app");

    render(<LegalNotice action="creating an account" />);

    expect(
      screen.getByText(
        /By creating an account, you confirm that you are 18 or over/,
      ),
    ).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Terms of use" })).toHaveAttribute(
      "href",
      "https://example.test/app/terms",
    );
    expect(
      screen.getByRole("link", { name: "Privacy policy" }),
    ).toHaveAttribute("href", "https://example.test/app/privacy");
  });

  it("renders nothing without NEXT_PUBLIC_LEGAL_BASE_URL", () => {
    vi.stubEnv("NEXT_PUBLIC_LEGAL_BASE_URL", undefined);

    const { container } = render(<LegalNotice action="creating an account" />);

    expect(container).toBeEmptyDOMElement();
  });
});
