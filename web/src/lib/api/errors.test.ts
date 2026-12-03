import { describe, expect, it } from "vitest";

import {
  ApiError,
  apiErrorFromResponse,
  isUnauthenticated,
  networkError,
} from "./errors";

describe("apiErrorFromResponse", () => {
  it("maps the API error shape", () => {
    const error = apiErrorFromResponse(422, {
      error: {
        code: "validation_failed",
        message: "Validation failed",
        fields: { email: ["has already been taken"] },
      },
    });

    expect(error).toBeInstanceOf(ApiError);
    expect(error).toMatchObject({
      status: 422,
      code: "validation_failed",
      message: "Validation failed",
      fields: { email: ["has already been taken"] },
    });
  });

  it("keeps null fields", () => {
    const error = apiErrorFromResponse(401, {
      error: { code: "unauthenticated", message: "Log in", fields: null },
    });

    expect(error.fields).toBeNull();
  });

  it("drops malformed fields", () => {
    const error = apiErrorFromResponse(422, {
      error: {
        code: "validation_failed",
        message: "Bad",
        fields: { url: "x" },
      },
    });

    expect(error.fields).toBeNull();
  });

  it.each([
    ["an HTML page", "<html>Bad Gateway</html>"],
    ["an empty body", undefined],
    ["JSON without the error shape", { message: "nope" }],
    ["an error without a code", { error: { message: "nope" } }],
  ])("maps %s to unexpected_response", (_name, body) => {
    const error = apiErrorFromResponse(502, body);

    expect(error).toMatchObject({
      status: 502,
      code: "unexpected_response",
      fields: null,
    });
    expect(error.message).toContain("502");
  });
});

describe("networkError", () => {
  it("has status 0 and keeps the cause", () => {
    const cause = new TypeError("fetch failed");
    const error = networkError(cause);

    expect(error).toMatchObject({ status: 0, code: "network_error" });
    expect(error.cause).toBe(cause);
  });
});

describe("isUnauthenticated", () => {
  it("is true only for the unauthenticated code", () => {
    expect(isUnauthenticated(new ApiError(401, "unauthenticated", ""))).toBe(
      true,
    );
    expect(
      isUnauthenticated(new ApiError(401, "invalid_credentials", "")),
    ).toBe(false);
    expect(isUnauthenticated(new Error("unauthenticated"))).toBe(false);
  });
});
