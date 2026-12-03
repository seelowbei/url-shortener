import { screen, waitFor } from "@testing-library/react";
import { delay, http, HttpResponse } from "msw";
import { beforeEach, describe, expect, it, vi } from "vitest";

import {
  apiPath,
  errorResponse,
  testUser,
  unauthenticated,
} from "@/test/handlers";
import { renderWithQuery } from "@/test/render";
import { server } from "@/test/server";

import { HeaderAccount } from "./header-account";

const router = vi.hoisted(() => ({ replace: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => router }));

const toast = vi.hoisted(() => ({ error: vi.fn() }));
vi.mock("sonner", () => ({ toast }));

describe("HeaderAccount", () => {
  beforeEach(() => {
    router.replace.mockReset();
    toast.error.mockReset();
  });

  it("shows a placeholder while loading", () => {
    server.use(http.get(apiPath("/api/me"), () => delay("infinite")));

    renderWithQuery(<HeaderAccount />);

    expect(screen.queryByRole("link")).toBeNull();
    expect(screen.queryByRole("button")).toBeNull();
  });

  it("links logged-out visitors to log in and sign up", async () => {
    server.use(http.get(apiPath("/api/me"), unauthenticated));

    renderWithQuery(<HeaderAccount />);

    expect(await screen.findByRole("link", { name: "Log in" })).toHaveAttribute(
      "href",
      "/login",
    );
    expect(screen.getByRole("link", { name: "Sign up" })).toHaveAttribute(
      "href",
      "/signup",
    );
  });

  it("shows the user menu with the email", async () => {
    const { user } = renderWithQuery(<HeaderAccount />);

    const trigger = await screen.findByRole("button", { name: testUser.email });
    expect(screen.getByRole("link", { name: "Dashboard" })).toHaveAttribute(
      "href",
      "/dashboard",
    );

    await user.click(trigger);

    expect(
      await screen.findByText(`Signed in as ${testUser.email}`),
    ).toBeVisible();
    expect(screen.getByRole("menuitem", { name: "Account" })).toHaveAttribute(
      "href",
      "/account",
    );
    expect(screen.getByRole("menuitem", { name: "Log out" })).toBeVisible();
  });

  it("logs out, clears the user and goes to the login page", async () => {
    const onLogout = vi.fn();
    server.use(
      http.delete(apiPath("/api/session"), () => {
        onLogout();
        return new HttpResponse(null, { status: 204 });
      }),
    );
    const { user, client } = renderWithQuery(<HeaderAccount />);

    await user.click(
      await screen.findByRole("button", { name: testUser.email }),
    );
    await user.click(await screen.findByRole("menuitem", { name: "Log out" }));

    await waitFor(() => expect(router.replace).toHaveBeenCalledWith("/login"));
    expect(onLogout).toHaveBeenCalledOnce();
    expect(client.getQueryData(["me"])).toBeNull();
    expect(await screen.findByRole("link", { name: "Log in" })).toBeVisible();
    expect(screen.queryByRole("button", { name: testUser.email })).toBeNull();
  });

  it("still goes to the login page when the session had already ended", async () => {
    server.use(http.delete(apiPath("/api/session"), unauthenticated));
    const { user } = renderWithQuery(<HeaderAccount />);

    await user.click(
      await screen.findByRole("button", { name: testUser.email }),
    );
    await user.click(await screen.findByRole("menuitem", { name: "Log out" }));

    await waitFor(() => expect(router.replace).toHaveBeenCalledWith("/login"));
    expect(toast.error).not.toHaveBeenCalled();
  });

  it("stays put and shows a toast when logging out fails", async () => {
    server.use(
      http.delete(apiPath("/api/session"), () =>
        errorResponse(500, "internal_error", "Oops."),
      ),
    );
    const { user } = renderWithQuery(<HeaderAccount />);

    await user.click(
      await screen.findByRole("button", { name: testUser.email }),
    );
    await user.click(await screen.findByRole("menuitem", { name: "Log out" }));

    await waitFor(() =>
      expect(toast.error).toHaveBeenCalledWith("Couldn't log out. Try again."),
    );
    expect(router.replace).not.toHaveBeenCalled();
  });
});
