import { screen, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { toast } from "sonner";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { User } from "@/lib/api/hooks";
import {
  apiPath,
  errorResponse,
  testPassword,
  testUser,
} from "@/test/handlers";
import { createTestQueryClient } from "@/test/query";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import {
  DeleteAccountDialog,
  WRONG_GOOGLE_ACCOUNT_MESSAGE,
} from "./delete-account-dialog";

const router = vi.hoisted(() => ({ replace: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => router }));
vi.mock("sonner", () => ({ toast: { success: vi.fn(), error: vi.fn() } }));
vi.mock("@/components/auth/google-button", () => ({
  GoogleButton: ({
    onCredential,
  }: {
    onCredential: (credential: string) => void;
  }) => <button onClick={() => onCredential("id-token")}>Fake Google</button>,
}));

const googleUser: User = {
  email: "google@example.com",
  has_password: false,
  tracked_links_limit: 3,
};

function respond(status: number, code?: string) {
  const bodies: unknown[] = [];
  server.use(
    http.delete(apiPath("/api/me"), async ({ request }) => {
      bodies.push(await request.json());
      return code
        ? errorResponse(status, code, "Nope.")
        : new HttpResponse(null, { status });
    }),
  );
  return bodies;
}

async function openDialog(user: User = testUser) {
  const client = createTestQueryClient();
  client.setQueryData(["me"], user);
  const result = renderWithQuery(<DeleteAccountDialog user={user} />, client);
  await result.user.click(
    screen.getByRole("button", { name: "Delete account" }),
  );
  return result;
}

async function confirmWithPassword(password = testPassword) {
  const result = await openDialog();
  await result.user.type(screen.getByLabelText("Current password"), password);
  await result.user.click(
    screen.getByRole("button", { name: "Delete account" }),
  );
  return result;
}

describe("DeleteAccountDialog", () => {
  beforeEach(() => {
    router.replace.mockReset();
    vi.mocked(toast.success).mockReset();
  });

  it("says what's deleted and that it can't be undone", async () => {
    await openDialog();

    const dialog = screen.getByRole("dialog", {
      name: "Delete your account?",
    });
    expect(dialog).toHaveAccessibleDescription(
      /every link you created.*can't be undone/,
    );
    expect(screen.getByLabelText("Current password")).toHaveAttribute(
      "autocomplete",
      "current-password",
    );
  });

  it("deletes with the password, clears the session and goes home", async () => {
    const bodies = respond(204);

    const { client } = await confirmWithPassword();

    await waitFor(() => expect(router.replace).toHaveBeenCalledWith("/"));
    expect(bodies).toEqual([{ account: { password: testPassword } }]);
    expect(toast.success).toHaveBeenCalledWith("Your account was deleted.");
    expect(client.getQueryData(["me"])).toBeNull();
  });

  it("shows a wrong password on the input", async () => {
    respond(422, "confirmation_failed");

    await confirmWithPassword("wrong password!");

    await waitFor(() =>
      expect(
        screen.getByLabelText("Current password"),
      ).toHaveAccessibleDescription("Wrong password."),
    );
    expect(router.replace).not.toHaveBeenCalled();
  });

  it("asks the visitor to slow down on 429", async () => {
    respond(429, "rate_limited");

    await confirmWithPassword();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Slow down — try again later.",
    );
  });

  it("requires the password before calling the API", async () => {
    const bodies = respond(204);
    const { user } = await openDialog();

    await user.click(screen.getByRole("button", { name: "Delete account" }));

    expect(await screen.findByText("Enter your password.")).toBeInTheDocument();
    expect(bodies).toEqual([]);
  });

  it("confirms an account without a password with Google", async () => {
    const bodies = respond(204);
    const { user } = await openDialog(googleUser);

    expect(screen.queryByLabelText("Current password")).toBeNull();
    await user.click(screen.getByRole("button", { name: "Fake Google" }));

    await waitFor(() => expect(router.replace).toHaveBeenCalledWith("/"));
    expect(bodies).toEqual([{ account: { google_credential: "id-token" } }]);
  });

  it("says when it's the wrong Google account", async () => {
    respond(422, "confirmation_failed");
    const { user } = await openDialog(googleUser);

    await user.click(screen.getByRole("button", { name: "Fake Google" }));

    expect(await screen.findByRole("alert")).toHaveTextContent(
      WRONG_GOOGLE_ACCOUNT_MESSAGE,
    );
  });

  it("says when Google is unavailable", async () => {
    respond(503, "google_unavailable");
    const { user } = await openDialog(googleUser);

    await user.click(screen.getByRole("button", { name: "Fake Google" }));

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Google sign-in is unavailable right now.",
    );
  });
});
