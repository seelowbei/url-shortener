import { screen, waitFor, within } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { NuqsTestingAdapter } from "nuqs/adapters/testing";
import { toast } from "sonner";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { Link } from "@/lib/api/hooks";
import { errorResponse, testLink } from "@/test/handlers";
import { createTestQueryClient } from "@/test/query";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { LinkDetail } from "./link-detail";
import { QR_DOWNLOAD_FAILED_MESSAGE } from "./link-qr";

const router = vi.hoisted(() => ({ replace: vi.fn(), push: vi.fn() }));
vi.mock("next/navigation", () => ({
  useRouter: () => router,
  useParams: () => ({ code: "my-docs" }),
}));
vi.mock("sonner", () => ({ toast: { success: vi.fn(), error: vi.fn() } }));

const link = testLink({
  code: "my-docs",
  short_url: "http://localhost:3000/my-docs",
  destination_url: "https://example.com/docs",
  clicks_count: 1234,
  analytics_enabled: true,
});

function serveLink(overrides: Partial<Link> = {}) {
  server.use(
    http.get("/api/links/:code", () =>
      HttpResponse.json({ ...link, ...overrides }),
    ),
  );
}

function renderDetail() {
  const client = createTestQueryClient();
  client.setDefaultOptions({ queries: { retry: false } });
  return renderWithQuery(
    <NuqsTestingAdapter>
      <LinkDetail code="my-docs" />
    </NuqsTestingAdapter>,
    client,
  );
}

async function renderLoaded(overrides: Partial<Link> = {}) {
  serveLink(overrides);
  const result = renderDetail();
  await screen.findByRole("heading", { name: link.short_url });
  return result;
}

beforeEach(() => {
  vi.clearAllMocks();
});

describe("LinkDetail", () => {
  it("shows the link", async () => {
    await renderLoaded();

    expect(
      screen.getByRole("link", { name: "https://example.com/docs" }),
    ).toHaveAttribute("href", "https://example.com/docs");
    expect(screen.getByText("All-time clicks").parentElement).toHaveTextContent(
      "All-time clicks1,234",
    );
    expect(screen.getByText("Active")).toBeInTheDocument();
    expect(
      await within(
        screen.getByRole("region", { name: "Analytics" }),
      ).findByText("Clicks, last 30 days"),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("img", { name: `QR code for ${link.short_url}` }),
    ).toHaveAttribute("src", "/api/links/my-docs/qr.svg");
  });

  it("shows not found for a link that isn't the user's", async () => {
    server.use(
      http.get("/api/links/:code", () =>
        errorResponse(404, "not_found", "Not found"),
      ),
    );
    renderDetail();

    expect(
      await screen.findByRole("heading", { name: "Link not found" }),
    ).toBeInTheDocument();
  });

  it("offers a retry when loading fails", async () => {
    server.use(
      http.get("/api/links/:code", () =>
        errorResponse(500, "internal_error", "Something went wrong"),
      ),
    );
    const { user } = renderDetail();

    await screen.findByRole("alert");
    serveLink();
    await user.click(screen.getByRole("button", { name: "Try again" }));

    expect(
      await screen.findByRole("heading", { name: link.short_url }),
    ).toBeInTheDocument();
  });

  it("warns about a flagged link", async () => {
    await renderLoaded({ status: "flagged" });

    expect(screen.getByRole("status")).toHaveTextContent(
      "Google Safe Browsing flagged this destination",
    );
  });

  it("says when analytics is off", async () => {
    await renderLoaded({ analytics_enabled: false });

    expect(
      within(screen.getByRole("region", { name: "Analytics" })).getByRole(
        "status",
      ),
    ).toHaveTextContent("Analytics is off");
    expect(screen.getByRole("switch", { name: "Analytics" })).not.toBeChecked();
  });

  describe("settings", () => {
    it("disables the link before the server answers", async () => {
      let respond = () => {};
      const answered = new Promise<void>((resolve) => {
        respond = resolve;
      });
      const bodies: unknown[] = [];
      server.use(
        http.patch("/api/links/:code", async ({ request }) => {
          bodies.push(await request.json());
          await answered;
          return HttpResponse.json({ ...link, status: "disabled" as const });
        }),
      );
      const { user } = await renderLoaded();

      await user.click(
        screen.getByRole("switch", { name: "Redirect visitors" }),
      );

      expect(screen.getByText("Disabled")).toBeInTheDocument();
      expect(
        screen.getByRole("switch", { name: "Redirect visitors" }),
      ).not.toBeChecked();
      expect(toast.success).not.toHaveBeenCalled();
      respond();
      await waitFor(() =>
        expect(toast.success).toHaveBeenCalledWith("Link disabled."),
      );
      expect(bodies).toEqual([{ link: { disabled: true } }]);
    });

    it("turns analytics on before the server answers", async () => {
      const bodies: unknown[] = [];
      server.use(
        http.patch("/api/links/:code", async ({ request }) => {
          bodies.push(await request.json());
          return HttpResponse.json({ ...link, analytics_enabled: true });
        }),
      );
      const { user } = await renderLoaded({ analytics_enabled: false });

      await user.click(screen.getByRole("switch", { name: "Analytics" }));

      expect(screen.getByRole("switch", { name: "Analytics" })).toBeChecked();
      await waitFor(() =>
        expect(toast.success).toHaveBeenCalledWith("Analytics on."),
      );
      expect(bodies).toEqual([{ link: { analytics_enabled: true } }]);
      expect(screen.queryByText(/Analytics is off/)).not.toBeInTheDocument();
    });

    it("puts analytics back off and explains the limit", async () => {
      server.use(
        http.patch("/api/links/:code", () =>
          errorResponse(422, "tracking_limit_reached", "Limit reached", {
            analytics_enabled: ["can be on for at most 3 links at a time"],
          }),
        ),
      );
      const { user } = await renderLoaded({ analytics_enabled: false });

      await user.click(screen.getByRole("switch", { name: "Analytics" }));

      await waitFor(() =>
        expect(toast.error).toHaveBeenCalledWith(
          "You've reached your limit of links with analytics on. Turn it off on another link first.",
        ),
      );
      expect(
        screen.getByRole("switch", { name: "Analytics" }),
      ).not.toBeChecked();
    });

    it("says when the link is enabled again", async () => {
      const { user } = await renderLoaded({ status: "disabled" });

      await user.click(
        screen.getByRole("switch", { name: "Redirect visitors" }),
      );

      await waitFor(() =>
        expect(toast.success).toHaveBeenCalledWith("Link enabled."),
      );
    });

    it("puts the switch back and says why when saving fails", async () => {
      server.use(
        http.patch("/api/links/:code", () =>
          errorResponse(429, "rate_limited", "Too many requests"),
        ),
      );
      const { user } = await renderLoaded();

      await user.click(
        screen.getByRole("switch", { name: "Redirect visitors" }),
      );

      await waitFor(() =>
        expect(toast.error).toHaveBeenCalledWith(
          "Slow down — try again later.",
        ),
      );
      expect(
        screen.getByRole("switch", { name: "Redirect visitors" }),
      ).toBeChecked();
      expect(toast.success).not.toHaveBeenCalled();
    });
  });

  describe("destination", () => {
    it("saves a new destination", async () => {
      const { user } = await renderLoaded();
      const input = screen.getByLabelText("Destination URL");

      await user.clear(input);
      await user.type(input, "https://example.org/new");
      await user.click(
        screen.getByRole("button", { name: "Save destination" }),
      );

      await waitFor(() =>
        expect(toast.success).toHaveBeenCalledWith("Destination updated."),
      );
      expect(
        screen.getByRole("link", { name: "https://example.org/new" }),
      ).toBeInTheDocument();
    });

    it("shows the server's error on the input", async () => {
      server.use(
        http.patch("/api/links/:code", () =>
          errorResponse(422, "validation_failed", "Validation failed", {
            destination_url: ["can't point to the short link domain"],
          }),
        ),
      );
      const { user } = await renderLoaded();
      const input = screen.getByLabelText("Destination URL");

      await user.clear(input);
      await user.type(input, "https://localhost/loop");
      await user.click(
        screen.getByRole("button", { name: "Save destination" }),
      );

      expect(
        await screen.findByText(
          "Destination URL can't point to the short link domain.",
        ),
      ).toBeInTheDocument();
      expect(input).toHaveAttribute("aria-invalid", "true");
    });

    it("checks the URL before sending it", async () => {
      const { user } = await renderLoaded();
      const input = screen.getByLabelText("Destination URL");

      await user.clear(input);
      await user.type(input, "not a url");
      await user.click(
        screen.getByRole("button", { name: "Save destination" }),
      );

      expect(
        await screen.findByText("Enter a full http:// or https:// URL."),
      ).toBeInTheDocument();
    });
  });

  describe("delete", () => {
    it("deletes the link and goes back to the dashboard", async () => {
      const { user } = await renderLoaded();

      await user.click(screen.getByRole("button", { name: "Delete link" }));
      const dialog = await screen.findByRole("dialog");
      await user.click(
        within(dialog).getByRole("button", { name: "Delete link" }),
      );

      await waitFor(() =>
        expect(router.replace).toHaveBeenCalledWith("/dashboard"),
      );
      expect(toast.success).toHaveBeenCalledWith("Link deleted.");
    });

    it("keeps the dialog open with the error when deleting fails", async () => {
      server.use(
        http.delete("/api/links/:code", () =>
          errorResponse(500, "internal_error", "Something went wrong"),
        ),
      );
      const { user } = await renderLoaded();

      await user.click(screen.getByRole("button", { name: "Delete link" }));
      const dialog = await screen.findByRole("dialog");
      await user.click(
        within(dialog).getByRole("button", { name: "Delete link" }),
      );

      expect(await within(dialog).findByRole("alert")).toHaveTextContent(
        "Something went wrong. Try again.",
      );
      expect(router.replace).not.toHaveBeenCalled();
    });
  });

  describe("QR download", () => {
    it("saves the SVG from the API", async () => {
      server.use(
        http.get(
          "/api/links/:code/qr.svg",
          () =>
            new HttpResponse('<svg xmlns="http://www.w3.org/2000/svg"/>', {
              headers: { "Content-Type": "image/svg+xml" },
            }),
        ),
      );
      vi.stubGlobal(
        "URL",
        class extends URL {
          static createObjectURL = () => "blob:qr";
          static revokeObjectURL = () => {};
        },
      );
      const click = vi
        .spyOn(HTMLAnchorElement.prototype, "click")
        .mockImplementation(() => {});
      const { user } = await renderLoaded();

      await user.click(screen.getByRole("button", { name: "SVG" }));

      await waitFor(() => expect(click).toHaveBeenCalled());
      expect(click.mock.contexts[0]).toMatchObject({
        download: "my-docs-qr.svg",
        href: "blob:qr",
      });
      click.mockRestore();
    });

    it("says so when the download fails", async () => {
      server.use(
        http.get("/api/links/:code/qr.svg", () =>
          errorResponse(404, "not_found", "Not found"),
        ),
      );
      const { user } = await renderLoaded();

      await user.click(screen.getByRole("button", { name: "PNG" }));

      await waitFor(() =>
        expect(toast.error).toHaveBeenCalledWith(QR_DOWNLOAD_FAILED_MESSAGE),
      );
    });
  });
});
