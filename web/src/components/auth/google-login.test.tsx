import { screen, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { toast } from "sonner";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { apiPath, errorResponse, googleUser } from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { GoogleLogin } from "./google-login";

vi.mock("sonner", () => ({
  toast: Object.assign(vi.fn(), { dismiss: vi.fn() }),
}));
vi.mock("./google-button", () => ({
  GoogleButton: ({
    onCredential,
    children,
  }: {
    onCredential: (credential: string) => void;
    children: React.ReactNode;
  }) => (
    <>
      <button onClick={() => onCredential("id-token")}>Fake Google</button>
      {children}
    </>
  ),
}));

function respondWith(passwordRemoved: boolean) {
  let body: unknown;
  server.use(
    http.post(apiPath("/api/auth/google"), async ({ request }) => {
      body = await request.json();
      return HttpResponse.json(
        { ...googleUser, password_removed: passwordRemoved },
        { status: 201 },
      );
    }),
  );
  return () => body;
}

async function signIn(legalAccepted?: boolean) {
  const result = renderWithQuery(<GoogleLogin legalAccepted={legalAccepted} />);
  await result.user.click(screen.getByRole("button", { name: "Fake Google" }));
  return result;
}

describe("GoogleLogin", () => {
  beforeEach(() => {
    vi.mocked(toast).mockReset();
    vi.mocked(toast.dismiss).mockReset();
  });

  it("sends the credential and sets me without password_removed", async () => {
    const sent = respondWith(false);

    const { client } = await signIn();

    await waitFor(() =>
      expect(client.getQueryData(["me"])).toEqual(googleUser),
    );
    expect(sent()).toEqual({
      google: { credential: "id-token", legal_accepted: false },
    });
    expect(toast).not.toHaveBeenCalled();
  });

  it("shows the linking notice until dismissed when the password was removed", async () => {
    respondWith(true);

    await signIn();

    await waitFor(() => expect(toast).toHaveBeenCalled());
    const [message, options] = vi.mocked(toast).mock.lastCall!;
    expect(options).toEqual({
      id: "password-removed",
      duration: Infinity,
      closeButton: true,
    });
    renderWithQuery(<>{message}</>);
    expect(
      screen.getByText(/your old password was removed/),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("link", { name: "Forgot password" }),
    ).toHaveAttribute("href", "/forgot-password?email=user%40example.com");
  });

  it("closes the linking notice when its link is followed", async () => {
    respondWith(true);

    await signIn();

    await waitFor(() => expect(toast).toHaveBeenCalled());
    const [message] = vi.mocked(toast).mock.lastCall!;
    const { user } = renderWithQuery(<>{message}</>);
    await user.click(screen.getByRole("link", { name: "Forgot password" }));

    expect(toast.dismiss).toHaveBeenCalledWith("password-removed");
  });

  it.each([
    [401, "invalid_google_credential", "Google sign-in failed. Try again."],
    [
      503,
      "google_unavailable",
      "Google sign-in is unavailable right now. Use your email and password.",
    ],
    [
      409,
      "google_account_exists",
      "An account with this email already exists. Log in with your password, or use Forgot password.",
    ],
    [429, "rate_limited", "Slow down — try again later."],
  ])("shows %i %s as an alert", async (status, code, message) => {
    server.use(
      http.post(apiPath("/api/auth/google"), () =>
        errorResponse(status, code, "Nope."),
      ),
    );

    const { client } = await signIn();

    expect(await screen.findByRole("alert")).toHaveTextContent(message);
    expect(client.getQueryData(["me"])).toBeUndefined();
  });
});

describe("GoogleLogin on the sign-up page", () => {
  it("sends legal_accepted with the credential", async () => {
    const sent = respondWith(false);

    const { client } = await signIn(true);

    await waitFor(() =>
      expect(client.getQueryData(["me"])).toEqual(googleUser),
    );
    expect(sent()).toEqual({
      google: { credential: "id-token", legal_accepted: true },
    });
  });
});
