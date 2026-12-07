"use client";

import { Button } from "@/components/ui/button";
import { statsRanges, type StatsRange } from "@/lib/api/hooks";
import { cn } from "@/lib/utils";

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
      className="inline-flex gap-1 self-start rounded-lg bg-muted p-1"
    >
      {statsRanges.map((range) => (
        <Button
          key={range}
          type="button"
          size="sm"
          variant="ghost"
          aria-pressed={range === value}
          className={cn(
            "text-muted-foreground",
            range === value &&
              "bg-card text-foreground ring-1 ring-border hover:bg-card",
          )}
          onClick={() => onChange(range)}
        >
          {labels[range]}
        </Button>
      ))}
    </div>
  );
}

export function rangeLabel(range: StatsRange) {
  return `last ${labels[range]}`;
}
