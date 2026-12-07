import { screen, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import type { components } from "@/lib/api/schema";
import {
  apiPath,
  errorResponse,
  testPassword,
  testUser,
  unauthenticated,
} from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { SignupForm } from "./signup-form";

const router = vi.hoisted(() => ({ replace: vi.fn(), push: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => router }));

function renderForm(next: string | null = null) {
  const result = renderWithQuery(<SignupForm next={next} />);
  const email = screen.getByLabelText("Email");
  const password = screen.getByLabelText("Password");
  const submit = screen.getByRole("button", { name: "Create account" });
  return { ...result, email, password, submit };
}

async function signUp(
  next: string | null = null,
  email = testUser.email,
  password = testPassword,
) {
  const form = renderForm(next);
  await form.user.type(form.email, email);
  await form.user.type(form.password, password);
  await form.user.click(form.submit);
  return form;
}

describe("SignupForm", () => {
  beforeEach(() => {
    router.replace.mockReset();
    server.use(http.get(apiPath("/api/me"), unauthenticated));
  });

  afterEach(() => {
    vi.unstubAllEnvs();
  });

  it("asks for agreement to the terms and privacy policy", () => {
    vi.stubEnv("NEXT_PUBLIC_LEGAL_BASE_URL", "https://example.test/app");

    renderForm();

    expect(
      screen.getByText(/By creating an account, you confirm/),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("link", { name: "Terms of use" }),
    ).toBeInTheDocument();
  });

  it("labels the inputs with the right autocomplete hints", () => {
    const { email, password } = renderForm();

    expect(email).toHaveAttribute("autocomplete", "email");
    expect(password).toHaveAttribute("autocomplete", "new-password");
    expect(password).toHaveAccessibleDescription("At least 12 characters.");
  });

  it("signs up with a trimmed email and goes to the dashboard", async () => {
    let body: components["schemas"]["UserCreate"] | undefined;
    server.use(
      http.post(apiPath("/api/registrations"), async ({ request }) => {
        body = (await request.json()) as components["schemas"]["UserCreate"];
        return HttpResponse.json(testUser, { status: 201 });
      }),
    );

    const { client } = await signUp(null, `  ${testUser.email} `);

    await waitFor(() =>
      expect(router.replace).toHaveBeenCalledWith("/dashboard"),
    );
    expect(body).toEqual({
      user: { email: testUser.email, password: testPassword },
    });
    expect(client.getQueryData(["me"])).toEqual(testUser);
  });

  it("goes to next after signing up", async () => {
    await signUp("/dashboard?page=2");

    await waitFor(() =>
      expect(router.replace).toHaveBeenCalledWith("/dashboard?page=2"),
    );
  });

  it("links to log in, keeping next", () => {
    renderForm("/links/abc");

    expect(screen.getByRole("link", { name: "Log in" })).toHaveAttribute(
      "href",
      "/login?next=%2Flinks%2Fabc",
    );
  });

  it.each([
    ["not-an-email", testPassword, "Enter a valid email address."],
    [`${"a".repeat(243)}@example.com`, testPassword, "at most 254 characters"],
    [testUser.email, "short", "Password must be at least 12 characters."],
    [testUser.email, "é".repeat(37), "Password is too long."],
  ])(
    "rejects %s / %s before calling the API",
    async (email, password, message) => {
      await signUp(null, email, password);

      expect(await screen.findByText(message, { exact: false })).toBeVisible();
      expect(router.replace).not.toHaveBeenCalled();
    },
  );

  it("maps server field errors onto the inputs", async () => {
    server.use(
      http.post(apiPath("/api/registrations"), () =>
        errorResponse(422, "validation_failed", "Invalid.", {
          email: ["has already been taken"],
        }),
      ),
    );

    const { email, password } = await signUp();

    await waitFor(() =>
      expect(email).toHaveAccessibleDescription(
        "Email has already been taken.",
      ),
    );
    expect(email).toHaveAttribute("aria-invalid", "true");
    expect(email).toHaveFocus();
    expect(password).not.toHaveAttribute("aria-invalid");
    expect(screen.queryByText("Something went wrong. Try again.")).toBeNull();
  });

  it("asks the visitor to slow down on 429", async () => {
    server.use(
      http.post(apiPath("/api/registrations"), () =>
        errorResponse(429, "rate_limited", "Too many requests."),
      ),
    );

    await signUp();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Slow down — try again later.",
    );
  });

  it("shows a generic message for unexpected errors", async () => {
    server.use(
      http.post(
        apiPath("/api/registrations"),
        () => new HttpResponse("oops", { status: 500 }),
      ),
    );

    await signUp();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Something went wrong. Try again.",
    );
  });
});
