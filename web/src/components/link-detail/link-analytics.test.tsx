import { screen, waitFor, within } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import {
  type OnUrlUpdateFunction,
  withNuqsTestingAdapter,
} from "nuqs/adapters/testing";
import { describe, expect, it, vi } from "vitest";

import { errorResponse, testStats } from "@/test/handlers";
import { createTestQueryClient } from "@/test/query";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { LinkAnalytics } from "./link-analytics";

function renderAnalytics(searchParams = "", analyticsEnabled = true) {
  const onUrlUpdate = vi.fn<OnUrlUpdateFunction>();
  const client = createTestQueryClient();
  client.setDefaultOptions({ queries: { retry: false } });
  const Nuqs = withNuqsTestingAdapter({
    searchParams,
    onUrlUpdate,
    hasMemory: true,
  });
  return {
    onUrlUpdate,
    ...renderWithQuery(
      <Nuqs>
        <LinkAnalytics code="my-docs" analyticsEnabled={analyticsEnabled} />
      </Nuqs>,
      client,
    ),
  };
}

function requestedRanges() {
  const ranges: (string | null)[] = [];
  server.use(
    http.get("/api/links/:code/stats", ({ request }) => {
      const range = new URL(request.url).searchParams.get("range");
      ranges.push(range);
      return HttpResponse.json(
        testStats(range === "7d" || range === "90d" ? range : "30d"),
      );
    }),
  );
  return ranges;
}

describe("LinkAnalytics", () => {
  it("shows the totals and breakdowns for the last 30 days by default", async () => {
    const ranges = requestedRanges();
    renderAnalytics();

    expect(await screen.findByText("Clicks, last 30 days")).toBeInTheDocument();
    expect(ranges).toEqual(["30d"]);
    expect(screen.getByRole("button", { name: "30 days" })).toHaveAttribute(
      "aria-pressed",
      "true",
    );
    expect(
      screen.getByText("Clicks, last 30 days").parentElement,
    ).toHaveTextContent("Clicks, last 30 days12");
    expect(screen.getByText("Unique visitors").parentElement).toHaveTextContent(
      "Unique visitors9",
    );
    expect(
      screen.getByRole("img", { name: /^12 clicks in the last 30 days/ }),
    ).toBeInTheDocument();

    const referrers = within(
      screen.getByRole("list", { name: "Top referrers" }),
    );
    expect(referrers.getByText("t.co")).toBeInTheDocument();
    expect(referrers.getByText("Direct")).toBeInTheDocument();

    const countries = within(
      screen.getByRole("list", { name: "Top countries" }),
    );
    expect(countries.getByText("Singapore")).toBeInTheDocument();
    expect(countries.getByText("Unknown")).toBeInTheDocument();

    const devices = within(screen.getByRole("list", { name: "Devices" }));
    expect(devices.getByText("Mobile")).toBeInTheDocument();
    expect(devices.getByText("58%")).toBeInTheDocument();
    expect(
      within(screen.getByRole("list", { name: "Browsers" })).getByText(
        "Safari",
      ),
    ).toBeInTheDocument();
  });

  it("reads the range from the URL", async () => {
    const ranges = requestedRanges();
    renderAnalytics("?range=7d");

    await screen.findByText("Clicks, last 7 days");
    expect(ranges).toEqual(["7d"]);
    expect(screen.getByRole("button", { name: "7 days" })).toHaveAttribute(
      "aria-pressed",
      "true",
    );
  });

  it("changes the range and puts it in the URL", async () => {
    const ranges = requestedRanges();
    const { user, onUrlUpdate } = renderAnalytics();
    await screen.findByText("Clicks, last 30 days");

    await user.click(screen.getByRole("button", { name: "90 days" }));

    await waitFor(() => expect(ranges).toEqual(["30d", "90d"]));
    expect(onUrlUpdate).toHaveBeenLastCalledWith(
      expect.objectContaining({ queryString: "?range=90d" }),
    );
    expect(
      await screen.findByRole("img", { name: /in the last 90 days/ }),
    ).toBeInTheDocument();
  });

  it("drops the default range from the URL", async () => {
    requestedRanges();
    const { user, onUrlUpdate } = renderAnalytics("?range=7d");
    await screen.findByText("Clicks, last 7 days");

    await user.click(screen.getByRole("button", { name: "30 days" }));

    await waitFor(() =>
      expect(onUrlUpdate).toHaveBeenLastCalledWith(
        expect.objectContaining({ queryString: "" }),
      ),
    );
  });

  it("shows an empty state for each chart when there are no clicks", async () => {
    server.use(
      http.get("/api/links/:code/stats", () =>
        HttpResponse.json(
          testStats("30d", {
            total_clicks: 0,
            unique_visitors: 0,
            timeseries: testStats("30d").timeseries.map((day) => ({
              ...day,
              clicks: 0,
            })),
            referrers: [],
            countries: [],
            devices: [],
            browsers: [],
          }),
        ),
      ),
    );
    renderAnalytics();

    await screen.findByText("Clicks, last 30 days");
    expect(screen.getAllByText("No clicks yet")).toHaveLength(5);
  });

  it("says when analytics is off", async () => {
    requestedRanges();
    renderAnalytics("", false);

    expect(screen.getByRole("status")).toHaveTextContent(
      "Analytics is off, so new clicks aren't recorded.",
    );
  });

  it("offers a retry when analytics are unavailable", async () => {
    let fail = true;
    server.use(
      http.get("/api/links/:code/stats", () =>
        fail
          ? errorResponse(
              503,
              "analytics_unavailable",
              "Analytics are temporarily unavailable",
            )
          : HttpResponse.json(testStats()),
      ),
    );
    const { user } = renderAnalytics();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Analytics temporarily unavailable",
    );

    fail = false;
    await user.click(screen.getByRole("button", { name: "Try again" }));

    expect(await screen.findByText("Clicks, last 30 days")).toBeInTheDocument();
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });

  it("shows a skeleton while loading", () => {
    renderAnalytics();

    expect(screen.getByLabelText("Loading analytics")).toBeInTheDocument();
  });
});
