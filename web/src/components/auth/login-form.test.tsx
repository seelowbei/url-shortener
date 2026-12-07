import { screen, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import {
  apiPath,
  errorResponse,
  testPassword,
  testUser,
  unauthenticated,
} from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { LoginForm } from "./login-form";

const router = vi.hoisted(() => ({ replace: vi.fn(), push: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => router }));

function renderForm(next: string | null = null) {
  const result = renderWithQuery(<LoginForm next={next} />);
  const email = screen.getByLabelText("Email");
  const password = screen.getByLabelText("Password");
  const submit = screen.getByRole("button", { name: "Log in" });
  return { ...result, email, password, submit };
}

async function logIn(next: string | null = null, password = testPassword) {
  const form = renderForm(next);
  await form.user.type(form.email, testUser.email);
  await form.user.type(form.password, password);
  await form.user.click(form.submit);
  return form;
}

describe("LoginForm", () => {
  beforeEach(() => {
    router.replace.mockReset();
    server.use(http.get(apiPath("/api/me"), unauthenticated));
  });

  afterEach(() => {
    vi.unstubAllEnvs();
  });

  it("shows the Google agreement notice", () => {
    vi.stubEnv("NEXT_PUBLIC_LEGAL_BASE_URL", "https://example.test/app");

    renderForm();

    expect(
      screen.getByText(/By continuing with Google, you confirm/),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("link", { name: "Privacy policy" }),
    ).toHaveAttribute("href", "https://example.test/app/privacy");
  });

  it("labels the inputs with the right autocomplete hints", () => {
    const { email, password } = renderForm();

    expect(email).toHaveAttribute("type", "email");
    expect(email).toHaveAttribute("autocomplete", "email");
    expect(password).toHaveAttribute("type", "password");
    expect(password).toHaveAttribute("autocomplete", "current-password");
  });

  it("logs in and goes to the dashboard", async () => {
    const { client } = await logIn();

    await waitFor(() =>
      expect(router.replace).toHaveBeenCalledWith("/dashboard"),
    );
    expect(client.getQueryData(["me"])).toEqual(testUser);
  });

  it("goes to next after logging in", async () => {
    await logIn("/links/abc?range=30d");

    await waitFor(() =>
      expect(router.replace).toHaveBeenCalledWith("/links/abc?range=30d"),
    );
  });

  it("links to sign up, keeping next", () => {
    renderForm("/dashboard?page=2");

    expect(
      screen.getByRole("link", { name: "Create an account" }),
    ).toHaveAttribute("href", "/signup?next=%2Fdashboard%3Fpage%3D2");
  });

  it("links to forgot password, keeping the typed email", async () => {
    const { user, email } = renderForm();
    const link = screen.getByRole("link", { name: "Forgot password?" });

    expect(link).toHaveAttribute("href", "/forgot-password");

    await user.type(email, " user+1@example.com");

    expect(link).toHaveAttribute(
      "href",
      "/forgot-password?email=user%2B1%40example.com",
    );
  });

  it("requires both fields before calling the API", async () => {
    const onRequest = vi.fn();
    server.events.on("request:start", ({ request }) => {
      if (request.method === "POST") onRequest();
    });
    const { user, email, password, submit } = renderForm();

    await user.click(submit);

    expect(await screen.findByText("Enter your email address.")).toBeVisible();
    expect(email).toHaveAttribute("aria-invalid", "true");
    expect(email).toHaveAccessibleDescription("Enter your email address.");
    expect(password).toHaveAccessibleDescription("Enter your password.");
    expect(email).toHaveFocus();
    expect(onRequest).not.toHaveBeenCalled();
    server.events.removeAllListeners();
  });

  it("shows wrong credentials as a form error", async () => {
    await logIn(null, "wrong password!");

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Wrong email or password.",
    );
    expect(router.replace).not.toHaveBeenCalled();
  });

  it("asks the visitor to slow down on 429", async () => {
    server.use(
      http.post(apiPath("/api/session"), () =>
        errorResponse(429, "rate_limited", "Too many requests."),
      ),
    );

    await logIn();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Slow down — try again later.",
    );
  });

  it("shows a generic message when the API can't be reached", async () => {
    server.use(http.post(apiPath("/api/session"), () => HttpResponse.error()));

    await logIn();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Couldn't reach the server.",
    );
  });

  it("maps field errors onto the inputs", async () => {
    server.use(
      http.post(apiPath("/api/session"), () =>
        errorResponse(422, "validation_failed", "Invalid.", {
          email: ["is invalid"],
        }),
      ),
    );

    const { email } = await logIn();

    await waitFor(() =>
      expect(email).toHaveAccessibleDescription("Email is invalid."),
    );
    expect(screen.queryByText("Something went wrong. Try again.")).toBeNull();
  });

  it("sends logged-in visitors on their way", async () => {
    server.use(http.get(apiPath("/api/me"), () => HttpResponse.json(testUser)));

    renderForm("/links/abc");

    await waitFor(() =>
      expect(router.replace).toHaveBeenCalledWith("/links/abc"),
    );
  });
});
