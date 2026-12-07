import { http, HttpResponse } from "msw";
import { describe, expect, it, vi } from "vitest";

import { server } from "@/test/server";
import { testStats } from "@/test/handlers";

import { ApiError } from "./errors";
import { getPublicStats, parseRange } from "./public-stats";

vi.mock("next/cache", () => ({ cacheLife: vi.fn() }));

const URL_PATTERN = "/api/public/links/:code/stats";

describe("parseRange", () => {
  it.each(["7d", "30d", "90d"])("accepts %s", (range) => {
    expect(parseRange(range)).toBe(range);
  });

  it.each([undefined, "1y", ["7d", "30d"]])(
    "falls back to 30d for %j",
    (value) => {
      expect(parseRange(value)).toBe("30d");
    },
  );
});

describe("getPublicStats", () => {
  it("returns the link and its stats for the range", async () => {
    let requested: URL | undefined;
    server.use(
      http.get(URL_PATTERN, ({ request, params }) => {
        requested = new URL(request.url);
        return HttpResponse.json({
          link: {
            code: String(params.code),
            short_url: `http://localhost:3000/${String(params.code)}`,
            destination_domain: "example.com",
            created_at: "2026-12-04T08:00:00Z",
          },
          stats: testStats("7d"),
        });
      }),
    );

    const result = await getPublicStats("my-docs", "7d");

    expect(requested?.pathname).toBe("/api/public/links/my-docs/stats");
    expect(requested?.searchParams.get("range")).toBe("7d");
    expect(result?.link.destination_domain).toBe("example.com");
    expect(result?.stats.range).toBe("7d");
  });

  it("returns null for a 404", async () => {
    server.use(
      http.get(URL_PATTERN, () =>
        HttpResponse.json(
          { error: { code: "not_found", message: "Not found", fields: null } },
          { status: 404 },
        ),
      ),
    );

    await expect(getPublicStats("nope", "30d")).resolves.toBeNull();
  });

  it("throws when analytics are unavailable", async () => {
    server.use(
      http.get(URL_PATTERN, () =>
        HttpResponse.json(
          {
            error: {
              code: "analytics_unavailable",
              message: "Analytics are temporarily unavailable",
              fields: null,
            },
          },
          { status: 503 },
        ),
      ),
    );

    await expect(getPublicStats("my-docs", "30d")).rejects.toMatchObject({
      status: 503,
      constructor: ApiError,
    });
  });
});
