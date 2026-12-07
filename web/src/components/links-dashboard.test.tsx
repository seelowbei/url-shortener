import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { http, HttpResponse } from "msw";
import {
  withNuqsTestingAdapter,
  type OnUrlUpdateFunction,
} from "nuqs/adapters/testing";
import type { ReactNode } from "react";
import { toast } from "sonner";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { Link } from "@/lib/api/hooks";
import {
  apiPath,
  errorResponse,
  testLink,
  testLinkPage,
} from "@/test/handlers";
import { createTestQueryClient, queryWrapper } from "@/test/query";
import { server } from "@/test/server";

import { LinksDashboard } from "./links-dashboard";

const router = { push: vi.fn() };
vi.mock("next/navigation", () => ({ useRouter: () => router }));
vi.mock("sonner", () => ({ toast: { success: vi.fn(), error: vi.fn() } }));

function link(index: number, overrides: Partial<Link> = {}) {
  const code = `code${index}`;
  return testLink({
    code,
    short_url: `http://localhost:3000/${code}`,
    destination_url: `https://example.com/page/${index}`,
    ...overrides,
  });
}

const firstPage = Array.from({ length: 25 }, (_, index) => link(index + 1));
const secondPage = [link(26)];

function servePages() {
  const requested: string[] = [];
  let releaseSecondPage = () => {};
  const secondPageReady = new Promise<void>((resolve) => {
    releaseSecondPage = resolve;
  });
  server.use(
    http.get(apiPath("/api/links"), async ({ request }) => {
      const page = Number(new URL(request.url).searchParams.get("page"));
      requested.push(String(page));
      if (page === 2) await secondPageReady;
      return HttpResponse.json(
        testLinkPage(page === 2 ? secondPage : firstPage, {
          page,
          pages: 2,
          count: 26,
        }),
      );
    }),
  );
  return { requested, releaseSecondPage };
}

function renderDashboard(searchParams = "") {
  const onUrlUpdate = vi.fn<OnUrlUpdateFunction>();
  const client = createTestQueryClient();
  client.setDefaultOptions({ queries: { retry: false } });
  const QueryWrapper = queryWrapper(client);
  const NuqsWrapper = withNuqsTestingAdapter({
    searchParams,
    onUrlUpdate,
    hasMemory: true,
  });
  const user = userEvent.setup();
  render(<LinksDashboard />, {
    wrapper: ({ children }: { children: ReactNode }) => (
      <QueryWrapper>
        <NuqsWrapper>{children}</NuqsWrapper>
      </QueryWrapper>
    ),
  });
  return { user, onUrlUpdate, client };
}

async function findTable() {
  return within(await screen.findByRole("table"));
}

describe("LinksDashboard", () => {
  beforeEach(() => {
    router.push.mockReset();
    vi.mocked(toast.success).mockReset();
    vi.mocked(toast.error).mockReset();
  });

  it("shows totals across all pages, not just the current one", async () => {
    server.use(
      http.get(apiPath("/api/links"), () =>
        HttpResponse.json(
          testLinkPage(
            [link(1, { clicks_count: 3 })],
            { pages: 2, count: 26 },
            { clicks: 4321, active: 24 },
          ),
        ),
      ),
    );

    renderDashboard();

    const totalClicks = await screen.findByText("Total clicks");
    const stats = within(totalClicks.closest("dl")!);
    expect(stats.getAllByRole("term").map((term) => term.textContent)).toEqual([
      "Links",
      "Total clicks",
      "Active",
    ]);
    expect(
      stats.getAllByRole("definition").map((value) => value.textContent),
    ).toEqual(["26", "4,321", "24"]);
  });

  it("shows a skeleton, then the links", async () => {
    server.use(
      http.get(apiPath("/api/links"), () =>
        HttpResponse.json(
          testLinkPage([
            link(1, {
              clicks_count: 1234,
              created_at: "2026-11-30T10:00:00Z",
            }),
            link(2, { status: "disabled" }),
            link(3, { status: "flagged" }),
          ]),
        ),
      ),
    );

    renderDashboard();

    expect(screen.getByLabelText("Loading links")).toBeInTheDocument();
    const table = await findTable();
    const rows = table.getAllByRole("row").slice(1);
    expect(rows).toHaveLength(3);

    const first = within(rows[0]!);
    expect(
      first.getByRole("link", { name: "localhost:3000/code1" }),
    ).toHaveAttribute("href", "/links/code1");
    expect(first.getByTitle("https://example.com/page/1")).toHaveTextContent(
      "https://example.com/page/1",
    );
    expect(first.getByText("1,234")).toBeInTheDocument();
    expect(first.getByText(/2026/)).toHaveAttribute(
      "datetime",
      "2026-11-30T10:00:00Z",
    );
    expect(first.getByText("Active")).toBeInTheDocument();
    expect(within(rows[1]!).getByText("Disabled")).toBeInTheDocument();
    expect(within(rows[2]!).getByText("Flagged")).toBeInTheDocument();

    expect(
      within(screen.getByRole("list", { name: "Links" })).getAllByRole(
        "listitem",
      ),
    ).toHaveLength(3);
    expect(
      screen.queryByRole("navigation", { name: "Pagination" }),
    ).not.toBeInTheDocument();
  });

  it("opens the link detail when a row is clicked", async () => {
    server.use(
      http.get(apiPath("/api/links"), () =>
        HttpResponse.json(testLinkPage([link(1)])),
      ),
    );
    const { user } = renderDashboard();

    const table = await findTable();
    await user.click(table.getByText("https://example.com/page/1"));

    expect(router.push).toHaveBeenCalledWith("/links/code1");
  });

  it("pages forward without flashing the skeleton and updates the URL", async () => {
    const { requested, releaseSecondPage } = servePages();
    const { user, onUrlUpdate } = renderDashboard();

    const table = await findTable();
    const pager = within(
      screen.getByRole("navigation", { name: "Pagination" }),
    );
    expect(pager.getByText("Page 1 of 2")).toBeInTheDocument();
    expect(pager.getByRole("button", { name: "Previous" })).toBeDisabled();

    await user.click(pager.getByRole("button", { name: "Next" }));

    await waitFor(() => expect(requested).toEqual(["1", "2"]));
    expect(onUrlUpdate).toHaveBeenLastCalledWith(
      expect.objectContaining({ queryString: "?page=2" }),
    );
    expect(onUrlUpdate.mock.lastCall?.[0].options).toMatchObject({
      history: "push",
      scroll: true,
    });
    expect(screen.queryByLabelText("Loading links")).not.toBeInTheDocument();
    expect(table.getByText("https://example.com/page/1")).toBeInTheDocument();
    expect(pager.getByRole("button", { name: "Next" })).toBeDisabled();

    releaseSecondPage();

    expect(
      await table.findByText("https://example.com/page/26"),
    ).toBeInTheDocument();
    expect(table.getAllByRole("row")).toHaveLength(2);
    expect(pager.getByText("Page 2 of 2")).toBeInTheDocument();
    expect(pager.getByRole("button", { name: "Next" })).toBeDisabled();
  });

  it("reads the page from the URL and drops it on page 1", async () => {
    const { releaseSecondPage } = servePages();
    releaseSecondPage();
    const { user, onUrlUpdate } = renderDashboard("?page=2");

    const table = await findTable();
    expect(table.getByText("https://example.com/page/26")).toBeInTheDocument();

    await user.click(screen.getByRole("button", { name: "Previous" }));

    expect(
      await table.findByText("https://example.com/page/1"),
    ).toBeInTheDocument();
    expect(onUrlUpdate).toHaveBeenLastCalledWith(
      expect.objectContaining({ queryString: "" }),
    );
  });

  it("offers page 1 when the page is past the last one", async () => {
    server.use(
      http.get(apiPath("/api/links"), ({ request }) => {
        const page = Number(new URL(request.url).searchParams.get("page"));
        return HttpResponse.json(
          testLinkPage(page === 1 ? firstPage : [], {
            page,
            pages: 2,
            count: 26,
          }),
        );
      }),
    );
    const { user } = renderDashboard("?page=9");

    await user.click(
      await screen.findByRole("button", { name: "Go to page 1" }),
    );

    expect(await findTable()).toBeTruthy();
  });

  it("shows the shorten form when there are no links, then the new link", async () => {
    let links: Link[] = [];
    server.use(
      http.get(apiPath("/api/links"), () =>
        HttpResponse.json(testLinkPage(links)),
      ),
      http.post(apiPath("/api/links"), () => {
        links = [link(1)];
        return HttpResponse.json(links[0], { status: 201 });
      }),
    );
    const { user } = renderDashboard();

    expect(
      await screen.findByRole("heading", { name: "Create your first link" }),
    ).toBeInTheDocument();

    await user.type(
      screen.getByLabelText("Long URL"),
      "https://example.com/page/1",
    );
    await user.click(screen.getByRole("button", { name: "Shorten" }));

    const table = await findTable();
    expect(
      table.getByRole("link", { name: "localhost:3000/code1" }),
    ).toBeInTheDocument();
  });

  it("shortens another link above the existing ones", async () => {
    let links = [link(1)];
    server.use(
      http.get(apiPath("/api/links"), () =>
        HttpResponse.json(testLinkPage(links)),
      ),
      http.post(apiPath("/api/links"), () => {
        links = [link(2), ...links];
        return HttpResponse.json(links[0], { status: 201 });
      }),
    );
    const { user } = renderDashboard();

    const table = await findTable();
    expect(
      screen.queryByRole("heading", { name: "Create your first link" }),
    ).toBeNull();
    const form = within(screen.getByRole("region", { name: "New link" }));
    await user.type(
      form.getByLabelText("Long URL"),
      "https://example.com/page/2",
    );
    await user.click(form.getByRole("button", { name: "Shorten" }));

    expect(
      await table.findByRole("link", { name: "localhost:3000/code2" }),
    ).toBeInTheDocument();
  });

  it("shows an error with a retry", async () => {
    let fail = true;
    server.use(
      http.get(apiPath("/api/links"), () =>
        fail
          ? errorResponse(500, "internal_error", "Something went wrong")
          : HttpResponse.json(testLinkPage([link(1)])),
      ),
    );
    const { user } = renderDashboard();

    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent("We couldn't load your links.");

    fail = false;
    await user.click(within(alert).getByRole("button", { name: "Try again" }));

    expect(await findTable()).toBeTruthy();
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });

  it("copies a short URL", async () => {
    server.use(
      http.get(apiPath("/api/links"), () =>
        HttpResponse.json(testLinkPage([link(1)])),
      ),
    );
    const { user } = renderDashboard();

    const table = await findTable();
    await user.click(table.getByRole("button", { name: "Copy short URL" }));

    await waitFor(() =>
      expect(toast.success).toHaveBeenCalledWith("Copied to clipboard."),
    );
    expect(await navigator.clipboard.readText()).toBe(
      "http://localhost:3000/code1",
    );
    expect(router.push).not.toHaveBeenCalled();
  });
});
