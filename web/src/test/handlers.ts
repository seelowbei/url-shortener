import { http, HttpResponse, type PathParams } from "msw";

import type { components, paths } from "@/lib/api/schema";

type Schemas = components["schemas"];
type ErrorBody = Schemas["Error"];
type User = Schemas["User"];

export const testUser: User = { email: "user@example.com" };
export const testPassword = "correct horse battery staple";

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
      return HttpResponse.json({ email: session.email }, { status: 201 });
    },
  ),
  http.post<PathParams, Schemas["UserCreate"], User | ErrorBody>(
    apiPath("/api/registrations"),
    async ({ request }) => {
      const { user } = await request.json();
      return HttpResponse.json({ email: user.email }, { status: 201 });
    },
  ),
  http.delete(
    apiPath("/api/session"),
    () => new HttpResponse(null, { status: 204 }),
  ),
];
