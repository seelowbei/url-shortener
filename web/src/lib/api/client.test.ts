import { http, HttpResponse } from "msw";
import { afterEach, describe, expect, it, vi } from "vitest";

import { apiPath, errorResponse, testUser } from "@/test/handlers";
import { server } from "@/test/server";

import { api, apiBaseUrl, createApiClient, unwrap } from "./client";
import { ApiError } from "./errors";

async function rejection(promise: Promise<unknown>): Promise<ApiError> {
  const error = await promise.then(
    () => {
      throw new Error("expected a rejection");
    },
    (reason: unknown) => reason,
  );
  expect(error).toBeInstanceOf(ApiError);
  return error as ApiError;
}

describe("apiBaseUrl", () => {
  afterEach(() => {
    vi.unstubAllEnvs();
  });

  it("is the page origin in the browser, so requests stay same-origin", () => {
    expect(apiBaseUrl()).toBe(window.location.origin);
  });

  it("is API_ORIGIN on the server", () => {
    vi.stubGlobal("window", undefined);
    vi.stubEnv("API_ORIGIN", "https://go-staging.example.com");

    expect(apiBaseUrl()).toBe("https://go-staging.example.com");
  });

  it("defaults to the local API on the server", () => {
    vi.stubGlobal("window", undefined);
    vi.stubEnv("API_ORIGIN", undefined);

    expect(apiBaseUrl()).toBe("http://localhost:3000");
  });
});

describe("api client", () => {
  it("calls same-origin /api paths with credentials", async () => {
    const fetchSpy = vi.spyOn(globalThis, "fetch");

    await expect(unwrap(api.GET("/api/me"))).resolves.toEqual(testUser);

    const request = fetchSpy.mock.calls[0][0] as Request;
    expect(request.url).toBe(`${window.location.origin}/api/me`);
    expect(request.credentials).toBe("include");
    fetchSpy.mockRestore();
  });

  it("calls API_ORIGIN when created for the server", async () => {
    server.use(
      http.get("https://api.example.com/api/me", () =>
        HttpResponse.json(testUser),
      ),
    );

    const client = createApiClient("https://api.example.com");

    await expect(unwrap(client.GET("/api/me"))).resolves.toEqual(testUser);
  });

  it("resolves 204 responses with no data", async () => {
    await expect(unwrap(api.DELETE("/api/session"))).resolves.toBeUndefined();
  });

  it("rejects error responses with an ApiError", async () => {
    server.use(
      http.post(apiPath("/api/registrations"), () =>
        errorResponse(422, "validation_failed", "Validation failed", {
          email: ["has already been taken"],
        }),
      ),
    );

    const error = await rejection(
      unwrap(
        api.POST("/api/registrations", {
          body: { user: { email: testUser.email, password: "x" } },
        }),
      ),
    );

    expect(error).toMatchObject({
      status: 422,
      code: "validation_failed",
      fields: { email: ["has already been taken"] },
    });
  });

  it("rejects non-JSON error responses with unexpected_response", async () => {
    server.use(
      http.get(apiPath("/api/me"), () =>
        HttpResponse.html("<h1>Bad Gateway</h1>", { status: 502 }),
      ),
    );

    const error = await rejection(unwrap(api.GET("/api/me")));

    expect(error).toMatchObject({ status: 502, code: "unexpected_response" });
  });

  it("rejects empty error responses with unexpected_response", async () => {
    server.use(
      http.delete(
        apiPath("/api/session"),
        () => new HttpResponse(null, { status: 403 }),
      ),
    );

    const error = await rejection(unwrap(api.DELETE("/api/session")));

    expect(error).toMatchObject({ status: 403, code: "unexpected_response" });
  });

  it("rejects successful non-JSON responses with unexpected_response", async () => {
    server.use(
      http.get(apiPath("/api/me"), () => HttpResponse.html("<html></html>")),
    );

    const error = await rejection(api.GET("/api/me"));

    expect(error).toMatchObject({ status: 200, code: "unexpected_response" });
  });

  it("rejects network failures with network_error", async () => {
    server.use(http.get(apiPath("/api/me"), () => HttpResponse.error()));

    const error = await rejection(api.GET("/api/me"));

    expect(error).toMatchObject({ status: 0, code: "network_error" });
  });

  it("passes aborts through unchanged", async () => {
    const controller = new AbortController();
    controller.abort();

    const error = await api
      .GET("/api/me", { signal: controller.signal })
      .catch((reason: unknown) => reason);

    expect(error).not.toBeInstanceOf(ApiError);
    expect(error).toMatchObject({ name: "AbortError" });
  });
});
