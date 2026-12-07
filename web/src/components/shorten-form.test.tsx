import { screen, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { toast } from "sonner";
import { beforeEach, describe, expect, it, vi } from "vitest";

import {
  apiPath,
  errorResponse,
  testLink,
  unauthenticated,
} from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { ShortenForm } from "./shorten-form";

vi.mock("sonner", () => ({ toast: { success: vi.fn(), error: vi.fn() } }));

const longUrl = "https://example.com/a/long/path";

function respondWith(response: () => Response) {
  const bodies: unknown[] = [];
  server.use(
    http.post(apiPath("/api/links"), async ({ request }) => {
      bodies.push(await request.json());
      return response();
    }),
  );
  return bodies;
}

async function submit(url = longUrl, alias?: string) {
  const result = renderWithQuery(<ShortenForm />);
  const urlInput = screen.getByLabelText("Long URL");
  await result.user.type(urlInput, url);
  if (alias !== undefined) {
    await result.user.click(
      screen.getByRole("button", { name: "Custom alias" }),
    );
    await result.user.type(screen.getByLabelText("Alias (optional)"), alias);
  }
  await result.user.click(screen.getByRole("button", { name: "Shorten" }));
  return { ...result, urlInput };
}

describe("ShortenForm", () => {
  beforeEach(() => {
    vi.mocked(toast.success).mockReset();
    vi.mocked(toast.error).mockReset();
    server.use(http.get(apiPath("/api/me"), unauthenticated));
  });

  it("shortens a URL and copies the short link", async () => {
    const bodies = respondWith(() =>
      HttpResponse.json(testLink(), { status: 201 }),
    );

    const { user, urlInput } = await submit();

    const shortLink = await screen.findByRole("link", {
      name: "http://localhost:3000/aZ3kP9q",
    });
    expect(shortLink).toHaveAttribute("href", "http://localhost:3000/aZ3kP9q");
    expect(bodies).toEqual([{ link: { url: longUrl } }]);
    expect(urlInput).toHaveValue("");

    await user.click(screen.getByRole("button", { name: "Copy" }));

    await waitFor(() =>
      expect(toast.success).toHaveBeenCalledWith("Copied to clipboard."),
    );
    expect(await navigator.clipboard.readText()).toBe(
      "http://localhost:3000/aZ3kP9q",
    );
  });

  it("says when an anonymous link expires", async () => {
    respondWith(() =>
      HttpResponse.json(testLink({ expires_at: "2026-12-11T08:00:00Z" }), {
        status: 201,
      }),
    );

    await submit();

    const expiry = await screen.findByText(/^Expires/);
    expect(expiry).toHaveTextContent("Sign up to keep your links.");
    expect(expiry.querySelector("time")).toHaveAttribute(
      "datetime",
      "2026-12-11T08:00:00Z",
    );
  });

  it("sends the alias when one is given", async () => {
    const bodies = respondWith(() =>
      errorResponse(422, "validation_failed", "Nope."),
    );

    await submit(longUrl, "my-docs");

    await waitFor(() =>
      expect(bodies).toEqual([{ link: { url: longUrl, alias: "my-docs" } }]),
    );
  });

  it("toggles the alias input with aria-expanded", async () => {
    const { user } = renderWithQuery(<ShortenForm />);
    const toggle = screen.getByRole("button", { name: "Custom alias" });

    expect(toggle).toHaveAttribute("aria-expanded", "false");
    expect(screen.queryByLabelText("Alias (optional)")).not.toBeInTheDocument();

    await user.click(toggle);

    expect(toggle).toHaveAttribute("aria-expanded", "true");
    expect(
      screen.getByLabelText("Alias (optional)"),
    ).toHaveAccessibleDescription(
      "3 to 30 letters, digits, dashes or underscores. Case-sensitive.",
    );
  });

  it("checks the URL and alias before calling the API", async () => {
    const bodies = respondWith(() => new HttpResponse(null, { status: 500 }));

    const { urlInput } = await submit("ftp://example.com", "no");

    expect(urlInput).toHaveAccessibleDescription(
      "Enter a full http:// or https:// URL.",
    );
    expect(urlInput).toHaveAttribute("aria-invalid", "true");
    expect(urlInput).toHaveFocus();
    expect(
      screen.getByLabelText("Alias (optional)"),
    ).toHaveAccessibleDescription(
      expect.stringContaining("Alias must be 3 to 30 letters"),
    );
    expect(bodies).toEqual([]);
  });

  it("maps 422 field errors onto the inputs", async () => {
    respondWith(() =>
      errorResponse(422, "validation_failed", "Validation failed", {
        url: ["can't point to the short link domain"],
        alias: ["is reserved"],
      }),
    );

    const { urlInput } = await submit("https://go.cellow.space/x", "admin");

    await waitFor(() =>
      expect(urlInput).toHaveAccessibleDescription(
        "URL can't point to the short link domain.",
      ),
    );
    expect(urlInput).toHaveFocus();
    expect(
      screen.getByLabelText("Alias (optional)"),
    ).toHaveAccessibleDescription(
      expect.stringContaining("Alias is reserved."),
    );
    expect(
      screen.queryByText("Something went wrong. Try again."),
    ).not.toBeInTheDocument();
  });

  it("shows a taken alias on the alias input", async () => {
    respondWith(() =>
      errorResponse(422, "alias_taken", "Alias is already taken", {
        alias: ["is already taken"],
      }),
    );

    await submit(longUrl, "my-docs");

    const aliasInput = screen.getByLabelText("Alias (optional)");
    await waitFor(() =>
      expect(aliasInput).toHaveAccessibleDescription(
        expect.stringContaining("Alias is already taken."),
      ),
    );
    expect(aliasInput).toHaveAttribute("aria-invalid", "true");
    expect(aliasInput).toHaveFocus();
  });

  it("asks the visitor to slow down on 429", async () => {
    respondWith(() => errorResponse(429, "rate_limited", "Too many requests"));

    await submit();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Slow down — try again later.",
    );
    expect(screen.queryByRole("link")).not.toBeInTheDocument();
  });

  it("says when the server can't be reached", async () => {
    respondWith(() => HttpResponse.error());

    await submit();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Couldn't reach the server.",
    );
  });

  describe("signed in", () => {
    beforeEach(() => server.resetHandlers());

    it("sends analytics off by default", async () => {
      const bodies = respondWith(() =>
        HttpResponse.json(testLink(), { status: 201 }),
      );
      const { user } = renderWithQuery(<ShortenForm />);
      const analytics = await screen.findByRole("switch", {
        name: "Track clicks",
      });

      expect(analytics).not.toBeChecked();
      await user.type(screen.getByLabelText("Long URL"), longUrl);
      await user.click(screen.getByRole("button", { name: "Shorten" }));

      await waitFor(() =>
        expect(bodies).toEqual([
          { link: { url: longUrl, analytics_enabled: false } },
        ]),
      );
    });

    it("explains the limit on links with analytics on", async () => {
      renderWithQuery(<ShortenForm />);

      expect(
        await screen.findByRole("switch", { name: "Track clicks" }),
      ).toHaveAccessibleDescription(/Up to 3 links can have it on\.$/);
    });

    it("says when the analytics limit is reached", async () => {
      respondWith(() =>
        errorResponse(422, "tracking_limit_reached", "Limit reached", {
          analytics_enabled: ["can be on for at most 3 links at a time"],
        }),
      );
      const { user } = renderWithQuery(<ShortenForm />);
      await user.click(
        await screen.findByRole("switch", { name: "Track clicks" }),
      );
      await user.type(screen.getByLabelText("Long URL"), longUrl);
      await user.click(screen.getByRole("button", { name: "Shorten" }));

      expect(await screen.findByRole("alert")).toHaveTextContent(
        "You've reached your limit of links with analytics on.",
      );
    });

    it("sends analytics on when switched on, then resets it", async () => {
      const bodies = respondWith(() =>
        HttpResponse.json(testLink(), { status: 201 }),
      );
      const { user } = renderWithQuery(<ShortenForm />);
      const analytics = await screen.findByRole("switch", {
        name: "Track clicks",
      });

      await user.click(analytics);
      await user.type(screen.getByLabelText("Long URL"), longUrl);
      await user.click(screen.getByRole("button", { name: "Shorten" }));

      await waitFor(() =>
        expect(bodies).toEqual([
          { link: { url: longUrl, analytics_enabled: true } },
        ]),
      );
      await waitFor(() => expect(analytics).not.toBeChecked());
    });
  });

  it("hides the analytics switch from visitors who aren't signed in", async () => {
    renderWithQuery(<ShortenForm />);

    await screen.findByLabelText("Long URL");
    await waitFor(() =>
      expect(
        screen.queryByRole("switch", { name: "Track clicks" }),
      ).not.toBeInTheDocument(),
    );
  });
});
