import * as Sentry from "@sentry/nextjs";
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import ErrorPage from "./error";

vi.mock("@sentry/nextjs", () => ({ captureException: vi.fn() }));

describe("Error", () => {
  it("reports the error and offers a retry", async () => {
    const error = new Error("boom");
    const retry = vi.fn();

    render(<ErrorPage error={error} retry={retry} />);
    await userEvent.click(screen.getByRole("button", { name: "Try again" }));

    expect(Sentry.captureException).toHaveBeenCalledWith(error);
    expect(retry).toHaveBeenCalledOnce();
    expect(
      screen.getByRole("heading", { name: "Something went wrong" }),
    ).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Go home" })).toHaveAttribute(
      "href",
      "/",
    );
  });
});
