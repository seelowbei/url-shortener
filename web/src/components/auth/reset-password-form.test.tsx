import { screen, waitFor } from "@testing-library/react";
import { http } from "msw";
import { toast } from "sonner";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import {
  apiPath,
  errorResponse,
  testResetToken,
  testUser,
} from "@/test/handlers";
import { createTestQueryClient } from "@/test/query";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { INVALID_LINK_MESSAGE, ResetPasswordForm } from "./reset-password-form";

const router = vi.hoisted(() => ({ replace: vi.fn(), push: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => router }));
vi.mock("sonner", () => ({ toast: { success: vi.fn(), error: vi.fn() } }));

function visit(hash: string) {
  window.history.replaceState(null, "", `/reset-password${hash}`);
}

function renderForm() {
  const client = createTestQueryClient();
  client.setQueryData(["me"], testUser);
  client.setQueryData(["links", 1], { data: [] });
  return renderWithQuery(<ResetPasswordForm />, client);
}

async function submitPassword(password = "brand new password") {
  const result = renderForm();
  await result.user.type(screen.getByLabelText("New password"), password);
  await result.user.click(
    screen.getByRole("button", { name: "Set new password" }),
  );
  return result;
}

describe("ResetPasswordForm", () => {
  beforeEach(() => {
    router.replace.mockReset();
    vi.mocked(toast.success).mockReset();
  });

  afterEach(() => window.history.replaceState(null, "", "/"));

  it("removes the token from the address bar", () => {
    visit(`#token=${testResetToken}`);

    renderForm();

    expect(window.location.hash).toBe("");
    expect(window.location.pathname).toBe("/reset-password");
    expect(screen.getByLabelText("New password")).toHaveAttribute(
      "autocomplete",
      "new-password",
    );
  });

  it("sets the password, logs out locally and goes to login", async () => {
    visit(`#token=${testResetToken}`);

    const { client } = await submitPassword();

    await waitFor(() => expect(router.replace).toHaveBeenCalledWith("/login"));
    expect(toast.success).toHaveBeenCalledWith(
      "Password updated. Log in with your new password.",
    );
    expect(client.getQueryData(["me"])).toBeNull();
    expect(client.getQueryData(["links", 1])).toBeUndefined();
  });

  it.each([
    ["no fragment", ""],
    ["an empty token", "#token="],
    ["another fragment", "#section"],
  ])("shows the expired message for %s", (_, hash) => {
    visit(hash);

    renderForm();

    expect(screen.getByRole("alert")).toHaveTextContent(INVALID_LINK_MESSAGE);
    expect(
      screen.getByRole("link", { name: "Send a new link" }),
    ).toHaveAttribute("href", "/forgot-password");
    expect(screen.queryByLabelText("New password")).toBeNull();
  });

  it("shows the expired message when the API rejects the token", async () => {
    visit("#token=expired");

    await submitPassword();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      INVALID_LINK_MESSAGE,
    );
    expect(router.replace).not.toHaveBeenCalled();
  });

  it("checks the password rules before calling the API", async () => {
    visit(`#token=${testResetToken}`);
    const onRequest = vi.fn();
    server.events.on("request:start", onRequest);

    await submitPassword("short");

    expect(screen.getByLabelText("New password")).toHaveAccessibleDescription(
      expect.stringContaining("Password must be at least 12 characters."),
    );
    expect(onRequest).not.toHaveBeenCalled();
    server.events.removeAllListeners();
  });

  it("maps a server password error onto the input", async () => {
    visit(`#token=${testResetToken}`);
    server.use(
      http.patch(apiPath("/api/password_reset"), () =>
        errorResponse(422, "validation_failed", "Invalid.", {
          password: ["is too long"],
        }),
      ),
    );

    await submitPassword();

    await waitFor(() =>
      expect(screen.getByLabelText("New password")).toHaveAccessibleDescription(
        expect.stringContaining("Password is too long."),
      ),
    );
  });

  it("asks the visitor to slow down on 429", async () => {
    visit(`#token=${testResetToken}`);
    server.use(
      http.patch(apiPath("/api/password_reset"), () =>
        errorResponse(429, "rate_limited", "Too many requests."),
      ),
    );

    await submitPassword();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Slow down — try again later.",
    );
  });
});
