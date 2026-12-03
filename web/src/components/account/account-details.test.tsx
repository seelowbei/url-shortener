import { screen } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { describe, expect, it, vi } from "vitest";

import { apiPath, testUser } from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { AccountDetails } from "./account-details";

vi.mock("next/navigation", () => ({ useRouter: () => ({ replace: vi.fn() }) }));

describe("AccountDetails", () => {
  it("shows the email and the delete account section", async () => {
    renderWithQuery(<AccountDetails />);

    expect(
      await screen.findByRole("heading", { name: "Account" }),
    ).toBeVisible();
    expect(screen.getByText(testUser.email)).toBeVisible();
    expect(
      screen.getByRole("region", { name: "Delete account" }),
    ).toContainElement(screen.getByRole("button", { name: "Delete account" }));
  });

  it("shows the change password form for an account with a password", async () => {
    renderWithQuery(<AccountDetails />);

    expect(
      await screen.findByRole("region", { name: "Change password" }),
    ).toContainElement(screen.getByLabelText("Current password"));
  });

  it("links a Google-only account to forgot password instead", async () => {
    server.use(
      http.get(apiPath("/api/me"), () =>
        HttpResponse.json({ email: "g+1@example.com", has_password: false }),
      ),
    );

    renderWithQuery(<AccountDetails />);

    expect(await screen.findByText(/You sign in with Google\./)).toBeVisible();
    expect(screen.queryByLabelText("Current password")).toBeNull();
    expect(
      screen.getByRole("link", { name: "Set a password" }),
    ).toHaveAttribute("href", "/forgot-password?email=g%2B1%40example.com");
  });
});
