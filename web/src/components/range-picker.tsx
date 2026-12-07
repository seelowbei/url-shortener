"use client";

import Link from "next/link";

import { Button } from "@/components/ui/button";
import { statsRanges, type StatsRange } from "@/lib/api/hooks";

const labels: Record<StatsRange, string> = {
  "7d": "7 days",
  "30d": "30 days",
  "90d": "90 days",
};

export function RangePicker({
  value,
  onChange,
}: {
  value: StatsRange;
  onChange: (range: StatsRange) => void;
}) {
  return (
    <div
      role="group"
      aria-label="Date range"
      className="inline-flex gap-1 self-start rounded-lg border p-1"
    >
      {statsRanges.map((range) => (
        <Button
          key={range}
          type="button"
          size="sm"
          variant={range === value ? "secondary" : "ghost"}
          aria-pressed={range === value}
          onClick={() => onChange(range)}
        >
          {labels[range]}
        </Button>
      ))}
    </div>
  );
}

export function RangeLinks({
  value,
  basePath,
  defaultRange,
}: {
  value: StatsRange;
  basePath: string;
  defaultRange: StatsRange;
}) {
  return (
    <nav
      aria-label="Date range"
      className="inline-flex gap-1 self-start rounded-lg border p-1"
    >
      {statsRanges.map((range) => (
        <Button
          key={range}
          asChild
          size="sm"
          variant={range === value ? "secondary" : "ghost"}
        >
          <Link
            href={
              range === defaultRange ? basePath : `${basePath}?range=${range}`
            }
            aria-current={range === value ? "page" : undefined}
            replace
            scroll={false}
          >
            {labels[range]}
          </Link>
        </Button>
      ))}
    </nav>
  );
}

export function rangeLabel(range: StatsRange) {
  return `last ${labels[range]}`;
}
