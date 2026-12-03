import { screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";

import { testUser } from "@/test/handlers";
import { renderWithQuery } from "@/test/render";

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
});
