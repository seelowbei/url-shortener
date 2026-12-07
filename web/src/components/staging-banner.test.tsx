import { render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

import { StagingBanner } from "./staging-banner";

describe("StagingBanner", () => {
  afterEach(() => {
    vi.unstubAllEnvs();
  });

  it("shows on staging", () => {
    vi.stubEnv("NEXT_PUBLIC_APP_ENV", "staging");

    render(<StagingBanner />);

    expect(screen.getByRole("note")).toHaveTextContent(
      "Staging. This is a test environment, not the live site.",
    );
  });

  it.each(["production", "development", undefined])(
    "shows nothing when the environment is %s",
    (env) => {
      vi.stubEnv("NEXT_PUBLIC_APP_ENV", env);

      const { container } = render(<StagingBanner />);

      expect(container).toBeEmptyDOMElement();
    },
  );
});
