import { screen, within } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { describe, expect, it } from "vitest";

import type { Link } from "@/lib/api/hooks";
import {
  apiPath,
  errorResponse,
  testLink,
  testLinkPage,
} from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { Home } from "./home";

function renderHome() {
  return renderWithQuery(<Home landing={<p>Landing page</p>} />);
}

describe("Home", () => {
  it("shows the landing page to logged-out visitors", async () => {
    server.use(
      http.get(apiPath("/api/me"), () =>
        errorResponse(401, "unauthenticated", "Log in first."),
      ),
    );
    renderHome();

    expect(await screen.findByText("Landing page")).toBeInTheDocument();
    expect(screen.queryByText("Total clicks")).not.toBeInTheDocument();
  });

  it("shows totals and the shorten form to a logged-in user", async () => {
    server.use(
      http.get(apiPath("/api/links"), () =>
        HttpResponse.json(
          testLinkPage(
            [testLink({ clicks_count: 3 })],
            { pages: 2, count: 26 },
            { clicks: 4321, active: 24 },
          ),
        ),
      ),
    );
    renderHome();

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
    expect(screen.getByRole("link", { name: "All links" })).toHaveAttribute(
      "href",
      "/dashboard",
    );
    const form = within(screen.getByRole("region", { name: "New link" }));
    expect(form.getByLabelText("Long URL")).toBeInTheDocument();
    expect(form.getByRole("switch", { name: "Track clicks" })).toBeVisible();
    expect(screen.queryByText("Landing page")).not.toBeInTheDocument();
  });

  it("hides totals until the user has a link, then shows them", async () => {
    let links: Link[] = [];
    server.use(
      http.get(apiPath("/api/links"), () =>
        HttpResponse.json(testLinkPage(links)),
      ),
      http.post(apiPath("/api/links"), () => {
        links = [testLink()];
        return HttpResponse.json(links[0], { status: 201 });
      }),
    );
    const { user } = renderHome();

    const urlInput = await screen.findByLabelText("Long URL");
    expect(screen.queryByText("Total clicks")).not.toBeInTheDocument();

    await user.type(urlInput, "https://example.com/page/1");
    await user.click(screen.getByRole("button", { name: "Shorten" }));

    expect(await screen.findByText("Your short link")).toBeInTheDocument();
    expect(await screen.findByText("Total clicks")).toBeInTheDocument();
  });
});
