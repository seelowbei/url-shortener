import { cacheLife } from "next/cache";

import { createApiClient } from "./client";
import { apiErrorFromResponse } from "./errors";
import { statsRanges, type StatsRange } from "./hooks";
import type { components } from "./schema";

export type PublicLinkStats = components["schemas"]["PublicLinkStats"];

export const DEFAULT_RANGE: StatsRange = "30d";

export function parseRange(value: string | string[] | undefined): StatsRange {
  return statsRanges.find((range) => range === value) ?? DEFAULT_RANGE;
}

export async function getPublicStats(
  code: string,
  range: StatsRange,
): Promise<PublicLinkStats | null> {
  "use cache";
  cacheLife({ stale: 60, revalidate: 60, expire: 300 });

  const { data, error, response } = await createApiClient().GET(
    "/api/public/links/{code}/stats",
    { params: { path: { code }, query: { range } } },
  );
  if (response.status === 404) return null;
  if (!response.ok || !data) throw apiErrorFromResponse(response.status, error);
  return data;
}
