import Link from "next/link";
import { notFound } from "next/navigation";

import { RangeLinks } from "@/components/range-picker";
import { StatsCharts } from "@/components/stats-charts";
import { Button } from "@/components/ui/button";
import type { StatsRange } from "@/lib/api/hooks";
import {
  DEFAULT_RANGE,
  getPublicStats,
  type PublicLinkStats,
} from "@/lib/api/public-stats";
import { displayUrl, formatDate } from "@/lib/utils";

export async function PublicStats({
  code,
  range,
}: {
  code: string;
  range: StatsRange;
}) {
  let result: PublicLinkStats | null;
  try {
    result = await getPublicStats(code, range);
  } catch {
    return <Unavailable />;
  }
  if (!result) notFound();

  const { link, stats } = result;
  return (
    <div className="flex flex-col gap-6">
      <PublicStatsHeader link={link} />
      <RangeLinks
        value={range}
        basePath={`/stats/${encodeURIComponent(code)}`}
        defaultRange={DEFAULT_RANGE}
      />
      <StatsCharts stats={stats} />
    </div>
  );
}

function PublicStatsHeader({ link }: { link: PublicLinkStats["link"] }) {
  return (
    <div className="flex flex-col gap-1">
      <h1 className="font-heading text-2xl font-semibold break-all sm:text-3xl">
        {displayUrl(link.short_url)}
      </h1>
      <p className="text-muted-foreground">
        Links to{" "}
        <span className="text-foreground">{link.destination_domain}</span>
        {" · "}
        Created{" "}
        <time dateTime={link.created_at}>{formatDate(link.created_at)}</time>
      </p>
    </div>
  );
}

function Unavailable() {
  return (
    <div role="alert" className="flex flex-col items-start gap-3">
      <h1 className="font-heading text-2xl font-semibold">Link stats</h1>
      <p>Analytics temporarily unavailable. Try again in a minute.</p>
      <Button asChild variant="outline">
        <Link href="/">Shorten a link</Link>
      </Button>
    </div>
  );
}
