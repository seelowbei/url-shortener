import { screen } from "@testing-library/react";
import { delay, http, HttpResponse } from "msw";
import { describe, expect, it, vi } from "vitest";

import { apiPath, testUser, unauthenticated } from "@/test/handlers";
import { createTestQueryClient } from "@/test/query";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { AppShell } from "./app-shell";

function renderShell(client = createTestQueryClient()) {
  return renderWithQuery(
    <AppShell>
      <p>Dashboard content</p>
    </AppShell>,
    client,
  );
}

describe("AppShell", () => {
  it("shows a skeleton until the user has loaded", () => {
    server.use(http.get(apiPath("/api/me"), () => delay("infinite")));

    renderShell();

    expect(screen.getByLabelText("Loading")).toHaveAttribute(
      "aria-busy",
      "true",
    );
    expect(screen.queryByText("Dashboard content")).toBeNull();
  });

  it("renders the page once the user has loaded", async () => {
    renderShell();

    expect(await screen.findByText("Dashboard content")).toBeVisible();
    expect(screen.queryByLabelText("Loading")).toBeNull();
  });

  it("keeps the skeleton and redirects when logged out", async () => {
    server.use(http.get(apiPath("/api/me"), unauthenticated));
    const navigate = vi.fn();
    const client = createTestQueryClient({
      location: () => ({ pathname: "/dashboard", search: "" }),
      navigate,
    });

    renderShell(client);

    await vi.waitFor(() =>
      expect(navigate).toHaveBeenCalledWith("/login?next=%2Fdashboard"),
    );
    expect(screen.getByLabelText("Loading")).toBeVisible();
    expect(screen.queryByText("Dashboard content")).toBeNull();
  });

  it("offers a retry when the user can't be loaded", async () => {
    let fail = true;
    server.use(
      http.get(apiPath("/api/me"), () =>
        fail ? HttpResponse.error() : HttpResponse.json(testUser),
      ),
    );
    const client = createTestQueryClient();
    client.setDefaultOptions({ queries: { retry: false } });
    const { user } = renderShell(client);

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "We couldn't load your account.",
    );

    fail = false;
    await user.click(screen.getByRole("button", { name: "Try again" }));

    expect(await screen.findByText("Dashboard content")).toBeVisible();
  });
});
