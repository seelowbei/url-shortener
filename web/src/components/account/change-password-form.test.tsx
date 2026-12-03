import { screen, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { toast } from "sonner";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { apiPath, errorResponse, testPassword } from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { ChangePasswordForm } from "./change-password-form";

vi.mock("sonner", () => ({ toast: { success: vi.fn(), error: vi.fn() } }));

function respond(
  status: number,
  code?: string,
  fields?: Record<string, string[]>,
) {
  const bodies: unknown[] = [];
  server.use(
    http.patch(apiPath("/api/me/password"), async ({ request }) => {
      bodies.push(await request.json());
      return code
        ? errorResponse(status, code, "Nope.", fields ?? null)
        : new HttpResponse(null, { status });
    }),
  );
  return bodies;
}

async function submit(current = testPassword, next = "brand new password") {
  const result = renderWithQuery(<ChangePasswordForm />);
  const currentInput = screen.getByLabelText("Current password");
  const newInput = screen.getByLabelText("New password");
  await result.user.type(currentInput, current);
  await result.user.type(newInput, next);
  await result.user.click(
    screen.getByRole("button", { name: "Change password" }),
  );
  return { ...result, currentInput, newInput };
}

describe("ChangePasswordForm", () => {
  beforeEach(() => vi.mocked(toast.success).mockReset());

  it("uses the right autocomplete hints", () => {
    renderWithQuery(<ChangePasswordForm />);

    expect(screen.getByLabelText("Current password")).toHaveAttribute(
      "autocomplete",
      "current-password",
    );
    expect(screen.getByLabelText("New password")).toHaveAttribute(
      "autocomplete",
      "new-password",
    );
  });

  it("changes the password, clears the form and confirms", async () => {
    const bodies = respond(204);

    const { currentInput, newInput } = await submit();

    await waitFor(() =>
      expect(toast.success).toHaveBeenCalledWith(
        "Password changed. Other devices have been logged out.",
      ),
    );
    expect(bodies).toEqual([
      {
        password_change: {
          current_password: testPassword,
          password: "brand new password",
        },
      },
    ]);
    expect(currentInput).toHaveValue("");
    expect(newInput).toHaveValue("");
  });

  it("shows a wrong current password on its input", async () => {
    respond(422, "confirmation_failed");

    const { currentInput } = await submit("wrong password!");

    await waitFor(() =>
      expect(currentInput).toHaveAccessibleDescription("Wrong password."),
    );
    expect(toast.success).not.toHaveBeenCalled();
  });

  it("maps a server error on the new password onto its input", async () => {
    respond(422, "validation_failed", { password: ["is too long"] });

    const { newInput } = await submit();

    await waitFor(() =>
      expect(newInput).toHaveAccessibleDescription(
        expect.stringContaining("New password is too long."),
      ),
    );
  });

  it("asks the visitor to slow down on 429", async () => {
    respond(429, "rate_limited");

    await submit();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Slow down — try again later.",
    );
  });

  it("rejects the current password as the new one before calling the API", async () => {
    const bodies = respond(204);

    const { newInput } = await submit(testPassword, testPassword);

    expect(newInput).toHaveAccessibleDescription(
      expect.stringContaining(
        "New password must be different from your current password.",
      ),
    );
    expect(bodies).toEqual([]);
  });

  it("checks both fields before calling the API", async () => {
    const bodies = respond(204);

    const { newInput } = await submit(testPassword, "short");

    expect(newInput).toHaveAccessibleDescription(
      expect.stringContaining("Password must be at least 12 characters."),
    );
    expect(bodies).toEqual([]);
  });
});
