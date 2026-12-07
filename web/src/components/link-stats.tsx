import type { LinkPage } from "@/lib/api/hooks";
import { formatNumber } from "@/lib/utils";

export function LinkStats({
  count,
  summary,
}: {
  count: number;
  summary: LinkPage["summary"];
}) {
  const stats = [
    { label: "Links", value: count },
    { label: "Total clicks", value: summary.clicks },
    { label: "Active", value: summary.active },
  ];

  return (
    <dl className="grid w-full grid-cols-3 gap-3">
      {stats.map(({ label, value }) => (
        <div
          key={label}
          className="flex min-w-0 flex-col gap-1 rounded-xl border bg-card px-4 py-3"
        >
          <dt className="truncate text-xs font-medium tracking-wider text-muted-foreground uppercase">
            {label}
          </dt>
          <dd className="font-heading text-2xl font-bold tracking-tight tabular-nums">
            {formatNumber(value)}
          </dd>
        </div>
      ))}
    </dl>
  );
}
