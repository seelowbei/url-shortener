import { describe, expect, it, vi } from "vitest";

import { ApiError } from "./errors";
import {
  createQueryClient,
  handleUnauthenticated,
  meQueryKey,
} from "./query-client";

const unauthenticated = new ApiError(
  401,
  "unauthenticated",
  "Log in to continue.",
);
const invalidCredentials = new ApiError(401, "invalid_credentials", "Wrong.");

function setup(pathname: string, search = "") {
  const navigate = vi.fn();
  const queryClient = createQueryClient();
  queryClient.setQueryData(meQueryKey, { email: "user@example.com" });
  const options = { location: () => ({ pathname, search }), navigate };
  return { navigate, queryClient, options };
}

describe("handleUnauthenticated", () => {
  it("clears me and redirects to login on app routes", () => {
    const { navigate, queryClient, options } = setup("/links/abc", "?range=7d");

    handleUnauthenticated(unauthenticated, queryClient, options);

    expect(queryClient.getQueryData(meQueryKey)).toBeNull();
    expect(navigate).toHaveBeenCalledWith(
      "/login?next=%2Flinks%2Fabc%3Frange%3D7d",
    );
  });

  it("clears me without redirecting on public pages", () => {
    const { navigate, queryClient, options } = setup("/");

    handleUnauthenticated(unauthenticated, queryClient, options);

    expect(queryClient.getQueryData(meQueryKey)).toBeNull();
    expect(navigate).not.toHaveBeenCalled();
  });

  it("ignores invalid_credentials", () => {
    const { navigate, queryClient, options } = setup("/dashboard");

    handleUnauthenticated(invalidCredentials, queryClient, options);

    expect(queryClient.getQueryData(meQueryKey)).toEqual({
      email: "user@example.com",
    });
    expect(navigate).not.toHaveBeenCalled();
  });

  it("ignores other errors", () => {
    const { navigate, queryClient, options } = setup("/dashboard");

    handleUnauthenticated(
      new ApiError(403, "forbidden", ""),
      queryClient,
      options,
    );
    handleUnauthenticated(new Error("boom"), queryClient, options);

    expect(queryClient.getQueryData(meQueryKey)).toEqual({
      email: "user@example.com",
    });
    expect(navigate).not.toHaveBeenCalled();
  });

  it("does nothing beyond clearing me without a location", () => {
    const navigate = vi.fn();
    const queryClient = createQueryClient();

    handleUnauthenticated(unauthenticated, queryClient, {
      location: () => undefined,
      navigate,
    });

    expect(queryClient.getQueryData(meQueryKey)).toBeNull();
    expect(navigate).not.toHaveBeenCalled();
  });
});

describe("createQueryClient", () => {
  it("handles unauthenticated errors from queries", async () => {
    const navigate = vi.fn();
    const queryClient = createQueryClient({
      location: () => ({ pathname: "/dashboard", search: "" }),
      navigate,
    });

    await queryClient
      .fetchQuery({
        queryKey: ["links", 1],
        queryFn: () => Promise.reject(unauthenticated),
      })
      .catch(() => {});

    expect(queryClient.getQueryData(meQueryKey)).toBeNull();
    expect(navigate).toHaveBeenCalledWith("/login?next=%2Fdashboard");
  });

  it("handles unauthenticated errors from mutations", async () => {
    const navigate = vi.fn();
    const queryClient = createQueryClient({
      location: () => ({ pathname: "/links/abc", search: "" }),
      navigate,
    });

    await queryClient
      .getMutationCache()
      .build(queryClient, { mutationFn: () => Promise.reject(unauthenticated) })
      .execute(undefined)
      .catch(() => {});

    expect(navigate).toHaveBeenCalledWith("/login?next=%2Flinks%2Fabc");
  });

  it("does not retry client errors", async () => {
    const queryClient = createQueryClient({ location: () => undefined });
    const queryFn = vi.fn(() =>
      Promise.reject(new ApiError(404, "not_found", "")),
    );

    await queryClient
      .fetchQuery({ queryKey: ["link", "x"], queryFn })
      .catch(() => {});

    expect(queryFn).toHaveBeenCalledTimes(1);
  });
});
