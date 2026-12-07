import { screen, waitFor } from "@testing-library/react";
import { http } from "msw";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { apiPath, unauthenticated } from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { AppNav } from "./app-nav";

const navigation = vi.hoisted(() => ({ pathname: "/dashboard" }));
vi.mock("next/navigation", () => ({
  usePathname: () => navigation.pathname,
}));

describe("AppNav", () => {
  beforeEach(() => {
    navigation.pathname = "/dashboard";
  });

  it("renders nothing for logged-out visitors", async () => {
    server.use(http.get(apiPath("/api/me"), unauthenticated));
    const { container, client } = renderWithQuery(<AppNav />);

    await waitFor(() => expect(client.isFetching()).toBe(0));
    expect(container).toBeEmptyDOMElement();
  });

  it("links to Links and Account and marks the current one", async () => {
    renderWithQuery(<AppNav />);

    const links = await screen.findByRole("link", { name: "Links" });
    expect(links).toHaveAttribute("href", "/dashboard");
    expect(links).toHaveAttribute("aria-current", "page");
    expect(screen.getByRole("link", { name: "Account" })).not.toHaveAttribute(
      "aria-current",
    );
  });

  it("keeps Links current on a link's detail page", async () => {
    navigation.pathname = "/links/abc123";
    renderWithQuery(<AppNav />);

    expect(await screen.findByRole("link", { name: "Links" })).toHaveAttribute(
      "aria-current",
      "page",
    );
  });
});
