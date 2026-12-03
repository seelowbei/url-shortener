import createClient, { type Middleware } from "openapi-fetch";

import { ApiError, apiErrorFromResponse, networkError } from "./errors";
import type { paths } from "./schema";

export function apiBaseUrl(): string {
  if (typeof window !== "undefined") return window.location.origin;
  return process.env.API_ORIGIN ?? "http://localhost:3000";
}

function isAbort(error: unknown): boolean {
  return error instanceof Error && error.name === "AbortError";
}

function hasBody(response: Response): boolean {
  return (
    response.status !== 204 && response.headers.get("Content-Length") !== "0"
  );
}

const errorMiddleware: Middleware = {
  onResponse({ response }) {
    const contentType = response.headers.get("Content-Type") ?? "";
    if (response.ok && hasBody(response) && !contentType.includes("json")) {
      throw apiErrorFromResponse(response.status, undefined);
    }
  },
  onError({ error }) {
    if (error instanceof ApiError || isAbort(error)) return;
    return networkError(error);
  },
};

export function createApiClient(baseUrl: string = apiBaseUrl()) {
  const client = createClient<paths>({
    baseUrl,
    credentials: "include",
    fetch: (request) => globalThis.fetch(request),
  });
  client.use(errorMiddleware);
  return client;
}

export const api = createApiClient();

type FetchResult<T> = { data?: T; error?: unknown; response: Response };

export async function unwrap<T>(request: Promise<FetchResult<T>>): Promise<T> {
  const { data, error, response } = await request;
  if (!response.ok) throw apiErrorFromResponse(response.status, error);
  return data as T;
}
