import { act, renderHook, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { describe, expect, it, vi } from "vitest";

import {
  apiPath,
  errorResponse,
  googleUser,
  testPassword,
  testLink,
  testLinkPage,
  testResetToken,
  testUser,
  unauthenticated,
} from "@/test/handlers";
import { createTestQueryClient, queryWrapper } from "@/test/query";
import { server } from "@/test/server";

import {
  linksQueryKey,
  useChangePassword,
  useCreateLink,
  useDeleteAccount,
  useGoogleLogin,
  useLinks,
  useLogin,
  useLogout,
  useMe,
  useRequestPasswordReset,
  useResetPassword,
  useSignup,
} from "./hooks";
import { meQueryKey } from "./query-client";

function renderWithClient<T>(hook: () => T, client = createTestQueryClient()) {
  return { client, ...renderHook(hook, { wrapper: queryWrapper(client) }) };
}

describe("useMe", () => {
  it("loads the current user", async () => {
    const { result } = renderWithClient(() => useMe());

    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.data).toEqual(testUser);
  });

  it("becomes null when logged out, and redirects on app routes", async () => {
    server.use(http.get(apiPath("/api/me"), unauthenticated));
    const navigate = vi.fn();
    const client = createTestQueryClient({
      location: () => ({ pathname: "/dashboard", search: "?page=2" }),
      navigate,
    });

    const { result } = renderWithClient(() => useMe(), client);

    await waitFor(() => expect(navigate).toHaveBeenCalled());
    expect(navigate).toHaveBeenCalledWith(
      "/login?next=%2Fdashboard%3Fpage%3D2",
    );
    await waitFor(() => expect(result.current.data).toBeNull());
  });

  it("does not redirect on public pages", async () => {
    server.use(http.get(apiPath("/api/me"), unauthenticated));
    const navigate = vi.fn();
    const client = createTestQueryClient({
      location: () => ({ pathname: "/", search: "" }),
      navigate,
    });

    const { result } = renderWithClient(() => useMe(), client);

    await waitFor(() => expect(result.current.data).toBeNull());
    expect(navigate).not.toHaveBeenCalled();
  });
});

describe("useLinks", () => {
  it("loads the requested page and keeps it while the next one loads", async () => {
    const requested: (string | null)[] = [];
    server.use(
      http.get(apiPath("/api/links"), ({ request }) => {
        const page = new URL(request.url).searchParams.get("page");
        requested.push(page);
        return HttpResponse.json(
          testLinkPage([testLink({ code: `code${page}` })], {
            page: Number(page),
            pages: 2,
            count: 26,
          }),
        );
      }),
    );

    const { result, rerender } = renderHook(({ page }) => useLinks(page), {
      initialProps: { page: 1 },
      wrapper: queryWrapper(createTestQueryClient()),
    });

    await waitFor(() => expect(result.current.data?.meta.page).toBe(1));

    rerender({ page: 2 });

    expect(result.current.data?.meta.page).toBe(1);
    expect(result.current.isPlaceholderData).toBe(true);
    await waitFor(() => expect(result.current.data?.meta.page).toBe(2));
    expect(result.current.data?.data[0]?.code).toBe("code2");
    expect(requested).toEqual(["1", "2"]);
  });
});

describe("useLogin", () => {
  it("logs in and sets me", async () => {
    const { result, client } = renderWithClient(() => useLogin());

    await act(() =>
      result.current.mutateAsync({
        email: testUser.email,
        password: testPassword,
      }),
    );

    expect(client.getQueryData(meQueryKey)).toEqual(testUser);
  });

  it("surfaces invalid_credentials without redirecting or clearing me", async () => {
    const navigate = vi.fn();
    const client = createTestQueryClient({
      location: () => ({ pathname: "/dashboard", search: "" }),
      navigate,
    });
    client.setQueryData(meQueryKey, null);
    const { result } = renderWithClient(() => useLogin(), client);

    act(() =>
      result.current.mutate({ email: testUser.email, password: "wrong" }),
    );

    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(result.current.error).toMatchObject({
      status: 401,
      code: "invalid_credentials",
    });
    expect(navigate).not.toHaveBeenCalled();
  });
});

describe("useSignup", () => {
  it("signs up and sets me", async () => {
    const { result, client } = renderWithClient(() => useSignup());

    await act(() =>
      result.current.mutateAsync({
        email: "new@example.com",
        password: testPassword,
      }),
    );

    expect(client.getQueryData(meQueryKey)).toEqual({
      email: "new@example.com",
      has_password: true,
    });
  });

  it("exposes validation fields", async () => {
    server.use(
      http.post(apiPath("/api/registrations"), () =>
        errorResponse(422, "validation_failed", "Validation failed", {
          email: ["has already been taken"],
        }),
      ),
    );
    const { result, client } = renderWithClient(() => useSignup());

    act(() =>
      result.current.mutate({ email: testUser.email, password: testPassword }),
    );

    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(result.current.error).toMatchObject({
      fields: { email: ["has already been taken"] },
    });
    expect(client.getQueryData(meQueryKey)).toBeUndefined();
  });
});

describe("useLogout", () => {
  it("logs out and clears the cache", async () => {
    const client = createTestQueryClient();
    client.setQueryData(meQueryKey, testUser);
    client.setQueryData(["links", 1], { links: [] });
    const { result } = renderWithClient(() => useLogout(), client);

    await act(() => result.current.mutateAsync());

    expect(client.getQueryData(meQueryKey)).toBeNull();
    expect(client.getQueryData(["links", 1])).toBeUndefined();
  });

  it("clears the cache when the session had already expired", async () => {
    server.use(http.delete(apiPath("/api/session"), unauthenticated));
    const client = createTestQueryClient();
    client.setQueryData(meQueryKey, testUser);
    client.setQueryData(["links", 1], { links: [] });
    const { result } = renderWithClient(() => useLogout(), client);

    act(() => result.current.mutate());

    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(client.getQueryData(meQueryKey)).toBeNull();
    expect(client.getQueryData(["links", 1])).toBeUndefined();
  });

  it("keeps the cache when logout fails for another reason", async () => {
    server.use(
      http.delete(apiPath("/api/session"), () =>
        errorResponse(403, "forbidden_origin", "Origin not allowed"),
      ),
    );
    const client = createTestQueryClient();
    client.setQueryData(meQueryKey, testUser);
    const { result } = renderWithClient(() => useLogout(), client);

    act(() => result.current.mutate());

    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(client.getQueryData(meQueryKey)).toEqual(testUser);
  });
});

describe("useRequestPasswordReset", () => {
  it("accepts the empty 202", async () => {
    const { result } = renderWithClient(() => useRequestPasswordReset());

    await expect(
      result.current.mutateAsync({ email: testUser.email }),
    ).resolves.toBeUndefined();
  });
});

describe("useResetPassword", () => {
  it("removes every query and sets me to null", async () => {
    const client = createTestQueryClient();
    client.setQueryData(meQueryKey, testUser);
    client.setQueryData(["links", 1], { data: [] });
    const { result } = renderWithClient(() => useResetPassword(), client);

    await act(() =>
      result.current.mutateAsync({
        token: testResetToken,
        password: "brand new password",
      }),
    );

    expect(client.getQueryData(meQueryKey)).toBeNull();
    expect(client.getQueryData(["links", 1])).toBeUndefined();
  });

  it("keeps the cache when the token is rejected", async () => {
    const client = createTestQueryClient();
    client.setQueryData(meQueryKey, testUser);
    const { result } = renderWithClient(() => useResetPassword(), client);

    await expect(
      result.current.mutateAsync({
        token: "expired",
        password: "brand new password",
      }),
    ).rejects.toMatchObject({ status: 422, code: "invalid_token" });
    expect(client.getQueryData(meQueryKey)).toEqual(testUser);
  });
});

describe("useGoogleLogin", () => {
  it("sets me to the user without password_removed", async () => {
    server.use(
      http.post(apiPath("/api/auth/google"), () =>
        HttpResponse.json(
          { ...googleUser, password_removed: true },
          { status: 201 },
        ),
      ),
    );
    const { client, result } = renderWithClient(() => useGoogleLogin());

    const session = await act(() => result.current.mutateAsync("id-token"));

    expect(session.password_removed).toBe(true);
    expect(client.getQueryData(meQueryKey)).toEqual(googleUser);
  });
});

describe("useDeleteAccount", () => {
  it("removes every query and sets me to null", async () => {
    let body: unknown;
    server.use(
      http.delete(apiPath("/api/me"), async ({ request }) => {
        body = await request.json();
        return new HttpResponse(null, { status: 204 });
      }),
    );
    const client = createTestQueryClient();
    client.setQueryData(meQueryKey, testUser);
    client.setQueryData(["links", 1], { data: [] });
    const { result } = renderWithClient(() => useDeleteAccount(), client);

    await act(() => result.current.mutateAsync({ password: testPassword }));

    expect(body).toEqual({ account: { password: testPassword } });
    expect(client.getQueryData(meQueryKey)).toBeNull();
    expect(client.getQueryData(["links", 1])).toBeUndefined();
  });

  it("keeps the cache on confirmation_failed", async () => {
    server.use(
      http.delete(apiPath("/api/me"), () =>
        errorResponse(422, "confirmation_failed", "Wrong password."),
      ),
    );
    const client = createTestQueryClient();
    client.setQueryData(meQueryKey, testUser);
    const { result } = renderWithClient(() => useDeleteAccount(), client);

    await expect(
      result.current.mutateAsync({ password: "wrong" }),
    ).rejects.toMatchObject({ status: 422, code: "confirmation_failed" });
    expect(client.getQueryData(meQueryKey)).toEqual(testUser);
  });
});

describe("useChangePassword", () => {
  it("sends both passwords and keeps me", async () => {
    let body: unknown;
    server.use(
      http.patch(apiPath("/api/me/password"), async ({ request }) => {
        body = await request.json();
        return new HttpResponse(null, { status: 204 });
      }),
    );
    const client = createTestQueryClient();
    client.setQueryData(meQueryKey, testUser);
    const { result } = renderWithClient(() => useChangePassword(), client);

    await act(() =>
      result.current.mutateAsync({
        current_password: testPassword,
        password: "brand new password",
      }),
    );

    expect(body).toEqual({
      password_change: {
        current_password: testPassword,
        password: "brand new password",
      },
    });
    expect(client.getQueryData(meQueryKey)).toEqual(testUser);
  });
});

describe("useCreateLink", () => {
  it("creates a link and invalidates the links list", async () => {
    const client = createTestQueryClient();
    client.setQueryData([...linksQueryKey, 1], { data: [] });
    const { result } = renderWithClient(() => useCreateLink(), client);

    let link: unknown;
    await act(async () => {
      link = await result.current.mutateAsync({
        url: "https://example.com/a/long/path",
        alias: "my-docs",
      });
    });

    expect(link).toEqual(
      testLink({
        code: "my-docs",
        short_url: "http://localhost:3000/my-docs",
        custom_alias: true,
      }),
    );
    expect(client.getQueryState([...linksQueryKey, 1])?.isInvalidated).toBe(
      true,
    );
  });
});
