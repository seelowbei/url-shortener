"use client";

import { parseAsStringLiteral, useQueryState } from "nuqs";

import { RangePicker } from "@/components/range-picker";
import { StatsCharts, StatsChartsSkeleton } from "@/components/stats-charts";
import { Button } from "@/components/ui/button";
import { ApiError } from "@/lib/api/errors";
import { statsRanges, useLinkStats, type StatsRange } from "@/lib/api/hooks";

const DEFAULT_RANGE: StatsRange = "30d";

function useRange() {
  const [range, setParam] = useQueryState(
    "range",
    parseAsStringLiteral(statsRanges)
      .withDefault(DEFAULT_RANGE)
      .withOptions({ history: "push", scroll: false }),
  );
  const setRange = (next: StatsRange) =>
    void setParam(next === DEFAULT_RANGE ? null : next);
  return [range, setRange] as const;
}

export function LinkAnalytics({
  code,
  analyticsEnabled,
}: {
  code: string;
  analyticsEnabled: boolean;
}) {
  const [range, setRange] = useRange();
  const { data, error, refetch, isRefetching, isPlaceholderData } =
    useLinkStats(code, range);

  let content;
  if (error) {
    const unavailable = error instanceof ApiError && error.status === 503;
    content = (
      <div role="alert" className="flex flex-col items-start gap-3">
        <p>
          {unavailable
            ? "Analytics temporarily unavailable."
            : "We couldn't load analytics."}
        </p>
        <Button
          variant="outline"
          onClick={() => void refetch()}
          disabled={isRefetching}
        >
          Try again
        </Button>
      </div>
    );
  } else if (data) {
    content = <StatsCharts stats={data} busy={isPlaceholderData} />;
  } else {
    content = <StatsChartsSkeleton />;
  }

  return (
    <section
      aria-labelledby="analytics-heading"
      className="flex flex-col gap-4"
    >
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2
          id="analytics-heading"
          className="font-heading text-lg font-semibold tracking-tight"
        >
          Analytics
        </h2>
        <RangePicker value={range} onChange={setRange} />
      </div>
      {!analyticsEnabled && (
        <p
          role="status"
          className="rounded-lg border bg-muted/50 px-3 py-2 text-sm text-muted-foreground"
        >
          Analytics is off, so new clicks aren&apos;t recorded. Turn it on in
          Settings.
        </p>
      )}
      {content}
    </section>
  );
}
