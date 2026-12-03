import type { components } from "./schema";

type ErrorBody = components["schemas"]["Error"];
type Fields = ErrorBody["error"]["fields"];

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly fields: Fields;

  constructor(
    status: number,
    code: string,
    message: string,
    fields: Fields = null,
  ) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
    this.fields = fields;
  }
}

function isErrorBody(body: unknown): body is ErrorBody {
  if (typeof body !== "object" || body === null || !("error" in body)) {
    return false;
  }
  const error = body.error;
  return (
    typeof error === "object" &&
    error !== null &&
    "code" in error &&
    typeof error.code === "string" &&
    "message" in error &&
    typeof error.message === "string"
  );
}

function isFields(value: unknown): value is NonNullable<Fields> {
  return (
    typeof value === "object" &&
    value !== null &&
    !Array.isArray(value) &&
    Object.values(value).every(
      (messages) =>
        Array.isArray(messages) &&
        messages.every((message) => typeof message === "string"),
    )
  );
}

export function apiErrorFromResponse(status: number, body: unknown): ApiError {
  if (isErrorBody(body)) {
    const { code, message, fields } = body.error;
    return new ApiError(
      status,
      code,
      message,
      isFields(fields) ? fields : null,
    );
  }
  return new ApiError(
    status,
    "unexpected_response",
    `The API returned an unexpected response (HTTP ${status}).`,
  );
}

export function networkError(cause: unknown): ApiError {
  const error = new ApiError(0, "network_error", "Could not reach the API.");
  error.cause = cause;
  return error;
}

export function isUnauthenticated(error: unknown): error is ApiError {
  return error instanceof ApiError && error.code === "unauthenticated";
}
