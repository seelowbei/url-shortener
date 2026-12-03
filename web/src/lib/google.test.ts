import { afterEach, describe, expect, it, vi } from "vitest";

import { GOOGLE_ORIGINS, googleClientId } from "./google";

describe("googleClientId", () => {
  afterEach(() => vi.unstubAllEnvs());

  it.each(GOOGLE_ORIGINS)("returns the client ID on %s", (origin) => {
    vi.stubEnv("NEXT_PUBLIC_GOOGLE_CLIENT_ID", "client-id");

    expect(googleClientId(origin)).toBe("client-id");
  });

  it("returns null on a PR preview origin", () => {
    vi.stubEnv("NEXT_PUBLIC_GOOGLE_CLIENT_ID", "client-id");

    expect(
      googleClientId("https://url-shortener-git-feature.vercel.app"),
    ).toBeNull();
  });

  it.each([undefined, ""])("returns null when the client ID is %j", (id) => {
    vi.stubEnv("NEXT_PUBLIC_GOOGLE_CLIENT_ID", id);

    expect(googleClientId("http://localhost:3001")).toBeNull();
  });
});
