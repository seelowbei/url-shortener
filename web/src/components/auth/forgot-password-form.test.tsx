import { screen } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { describe, expect, it, vi } from "vitest";

import { apiPath, errorResponse } from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { ForgotPasswordForm, RESET_SENT_MESSAGE } from "./forgot-password-form";

function renderForm(email = "") {
  const result = renderWithQuery(<ForgotPasswordForm email={email} />);
  const input = screen.getByLabelText("Email");
  const submit = screen.getByRole("button", { name: "Send reset link" });
  return { ...result, input, submit };
}

async function submitEmail(email = "user@example.com") {
  const form = renderForm();
  await form.user.type(form.input, email);
  await form.user.click(form.submit);
  return form;
}

describe("ForgotPasswordForm", () => {
  it("starts with the email from the login form", () => {
    const { input } = renderForm("user@example.com");

    expect(input).toHaveValue("user@example.com");
    expect(input).toHaveAttribute("autocomplete", "email");
  });

  it("sends the email and shows the neutral message", async () => {
    let body: unknown;
    server.use(
      http.post(apiPath("/api/password_reset"), async ({ request }) => {
        body = await request.json();
        return new HttpResponse(null, { status: 202 });
      }),
    );

    await submitEmail(" user@example.com ");

    expect(await screen.findByRole("status")).toHaveTextContent(
      RESET_SENT_MESSAGE,
    );
    expect(body).toEqual({ password_reset: { email: "user@example.com" } });
  });

  it("lets the visitor send another link, keeping the email", async () => {
    const requests = vi.fn();
    server.use(
      http.post(apiPath("/api/password_reset"), async ({ request }) => {
        requests(await request.json());
        return new HttpResponse(null, { status: 202 });
      }),
    );

    const { user } = await submitEmail();
    await user.click(
      await screen.findByRole("button", { name: "Send another link" }),
    );

    expect(screen.getByLabelText("Email")).toHaveValue("user@example.com");
    await user.click(screen.getByRole("button", { name: "Send reset link" }));
    await screen.findByRole("status");
    expect(requests).toHaveBeenCalledTimes(2);
  });

  it.each([
    ["a validation error", 422, "validation_failed"],
    ["a server error", 500, "internal_error"],
    ["a refused origin", 403, "invalid_origin"],
  ])("shows the neutral message on %s", async (_, status, code) => {
    server.use(
      http.post(apiPath("/api/password_reset"), () =>
        errorResponse(status, code, "Nope."),
      ),
    );

    await submitEmail();

    expect(await screen.findByRole("status")).toHaveTextContent(
      RESET_SENT_MESSAGE,
    );
  });

  it("asks the visitor to slow down on 429", async () => {
    server.use(
      http.post(apiPath("/api/password_reset"), () =>
        errorResponse(429, "rate_limited", "Too many requests."),
      ),
    );

    await submitEmail();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Slow down — try again later.",
    );
    expect(screen.queryByRole("status")).toBeNull();
  });

  it("says when the server can't be reached", async () => {
    server.use(
      http.post(apiPath("/api/password_reset"), () => HttpResponse.error()),
    );

    await submitEmail();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Couldn't reach the server.",
    );
  });

  it("requires a valid email before calling the API", async () => {
    const onRequest = vi.fn();
    server.events.on("request:start", onRequest);

    const { input } = await submitEmail("not-an-email");

    expect(input).toHaveAccessibleDescription("Enter a valid email address.");
    expect(onRequest).not.toHaveBeenCalled();
    server.events.removeAllListeners();
  });
});
