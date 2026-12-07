import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Suspense } from "react";

import { PublicStats } from "@/components/public-stats";
import { StatsChartsSkeleton } from "@/components/stats-charts";
import { formatNumber, displayUrl } from "@/lib/utils";
import {
  DEFAULT_RANGE,
  getPublicStats,
  parseRange,
} from "@/lib/api/public-stats";

const FALLBACK_TITLE = "Link stats | URL Shortener";

export async function generateMetadata({
  params,
}: PageProps<"/stats/[code]">): Promise<Metadata> {
  const { code } = await params;
  let result;
  try {
    result = await getPublicStats(code, DEFAULT_RANGE);
  } catch {
    return { title: FALLBACK_TITLE };
  }
  if (!result) notFound();

  const { link, stats } = result;
  const shortUrl = displayUrl(link.short_url);
  return {
    title: `${shortUrl} stats | URL Shortener`,
    description: `${formatNumber(stats.total_clicks)} clicks in the last 30 days on ${shortUrl}, a short link to ${link.destination_domain}.`,
  };
}

async function PublicStatsContent({
  params,
  searchParams,
}: PageProps<"/stats/[code]">) {
  const [{ code }, query] = await Promise.all([params, searchParams]);
  return <PublicStats code={code} range={parseRange(query.range)} />;
}

export default function PublicStatsPage(props: PageProps<"/stats/[code]">) {
  return (
    <main className="mx-auto flex w-full max-w-4xl flex-1 flex-col px-4 py-10">
      <Suspense fallback={<StatsChartsSkeleton />}>
        <PublicStatsContent {...props} />
      </Suspense>
    </main>
  );
}
