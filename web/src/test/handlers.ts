import { http, HttpResponse, type PathParams } from "msw";

import type { components, paths } from "@/lib/api/schema";

type Schemas = components["schemas"];
type ErrorBody = Schemas["Error"];
type User = Schemas["User"];
type Link = Schemas["Link"];
type LinkPage = Schemas["LinkPage"];

export const testUser: User = { email: "user@example.com", has_password: true };
export const googleUser: User = { email: testUser.email, has_password: false };
export const testPassword = "correct horse battery staple";
export const testResetToken = "reset-token--signed";

export function testLink(overrides: Partial<Link> = {}): Link {
  return {
    code: "aZ3kP9q",
    short_url: "http://localhost:3000/aZ3kP9q",
    destination_url: "https://example.com/a/long/path",
    custom_alias: false,
    clicks_count: 0,
    stats_public: false,
    status: "active",
    created_at: "2026-12-04T08:00:00Z",
    ...overrides,
  };
}

export function testLinkPage(
  data: Link[],
  meta: Partial<LinkPage["meta"]> = {},
  summary: Partial<LinkPage["summary"]> = {},
): LinkPage {
  return {
    data,
    meta: { page: 1, pages: 1, count: data.length, ...meta },
    summary: {
      clicks: data.reduce((sum, link) => sum + link.clicks_count, 0),
      active: data.filter((link) => link.status === "active").length,
      ...summary,
    },
  };
}

export function apiPath<P extends keyof paths>(path: P): P {
  return path;
}

export function errorResponse(
  status: number,
  code: string,
  message: string,
  fields: ErrorBody["error"]["fields"] = null,
) {
  return HttpResponse.json<ErrorBody>(
    { error: { code, message, fields } },
    { status },
  );
}

export const unauthenticated = () =>
  errorResponse(401, "unauthenticated", "Log in to continue.");

export const handlers = [
  http.get<PathParams, never, LinkPage | ErrorBody>(apiPath("/api/links"), () =>
    HttpResponse.json(testLinkPage([])),
  ),
  http.post<PathParams, Schemas["LinkCreate"], Link | ErrorBody>(
    apiPath("/api/links"),
    async ({ request }) => {
      const { link } = await request.json();
      const code = link.alias ?? "aZ3kP9q";
      return HttpResponse.json(
        testLink({
          code,
          short_url: `http://localhost:3000/${code}`,
          destination_url: link.url,
          custom_alias: Boolean(link.alias),
        }),
        { status: 201 },
      );
    },
  ),
  http.get<{ code: string }, never, Link | ErrorBody>(
    "/api/links/:code",
    ({ params }) =>
      HttpResponse.json(
        testLink({
          code: params.code,
          short_url: `http://localhost:3000/${params.code}`,
        }),
      ),
  ),
  http.patch<{ code: string }, Schemas["LinkUpdate"], Link | ErrorBody>(
    "/api/links/:code",
    async ({ params, request }) => {
      const { link } = await request.json();
      return HttpResponse.json(
        testLink({
          code: params.code,
          short_url: `http://localhost:3000/${params.code}`,
          ...(link.destination_url && {
            destination_url: link.destination_url,
          }),
          ...(link.stats_public !== undefined && {
            stats_public: link.stats_public,
          }),
          ...(link.disabled && { status: "disabled" as const }),
        }),
      );
    },
  ),
  http.delete(
    "/api/links/:code",
    () => new HttpResponse(null, { status: 204 }),
  ),
  http.get<PathParams, never, User | ErrorBody>(apiPath("/api/me"), () =>
    HttpResponse.json(testUser),
  ),
  http.post<PathParams, Schemas["SessionCreate"], User | ErrorBody>(
    apiPath("/api/session"),
    async ({ request }) => {
      const { session } = await request.json();
      if (
        session.email !== testUser.email ||
        session.password !== testPassword
      ) {
        return errorResponse(
          401,
          "invalid_credentials",
          "Wrong email or password.",
        );
      }
      return HttpResponse.json(
        { email: session.email, has_password: true },
        { status: 201 },
      );
    },
  ),
  http.post<PathParams, Schemas["UserCreate"], User | ErrorBody>(
    apiPath("/api/registrations"),
    async ({ request }) => {
      const { user } = await request.json();
      return HttpResponse.json(
        { email: user.email, has_password: true },
        { status: 201 },
      );
    },
  ),
  http.delete(
    apiPath("/api/session"),
    () => new HttpResponse(null, { status: 204 }),
  ),
  http.post(
    apiPath("/api/password_reset"),
    () =>
      new HttpResponse(null, {
        status: 202,
        headers: { "Content-Type": "text/html", "Content-Length": "0" },
      }),
  ),
  http.patch<PathParams, Schemas["PasswordResetUpdate"], null | ErrorBody>(
    apiPath("/api/password_reset"),
    async ({ request }) => {
      const { password_reset } = await request.json();
      if (password_reset.token !== testResetToken) {
        return errorResponse(
          422,
          "invalid_token",
          "This link is invalid or has expired",
        );
      }
      return new HttpResponse(null, { status: 204 });
    },
  ),
];
