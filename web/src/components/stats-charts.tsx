"use client";

import {
  Area,
  AreaChart,
  CartesianGrid,
  Cell,
  Pie,
  PieChart,
  XAxis,
  YAxis,
} from "recharts";

import { rangeLabel } from "@/components/range-picker";
import {
  ChartContainer,
  ChartTooltip,
  ChartTooltipContent,
  type ChartConfig,
} from "@/components/ui/chart";
import { Skeleton } from "@/components/ui/skeleton";
import type { LinkStats } from "@/lib/api/hooks";
import { cn, formatNumber } from "@/lib/utils";

type Breakdown = { label: string; clicks: number }[];

const EMPTY_MESSAGE = "No clicks yet";
const COLORS = [1, 2, 3, 4, 5].map((index) => `var(--chart-${index})`);
const dayFormat = new Intl.DateTimeFormat(undefined, {
  month: "short",
  day: "numeric",
  timeZone: "UTC",
});
const clicksConfig = {
  clicks: { label: "Clicks", color: "var(--chart-1)" },
} satisfies ChartConfig;

export function formatDay(date: string) {
  return dayFormat.format(new Date(`${date}T00:00:00Z`));
}

export function countryName(code: string | null) {
  if (!code) return "Unknown";
  try {
    return (
      new Intl.DisplayNames(undefined, { type: "region" }).of(code) ?? code
    );
  } catch {
    return code;
  }
}

export function referrerName(domain: string) {
  return domain === "$direct" ? "Direct" : domain;
}

export function StatsCharts({
  stats,
  busy = false,
}: {
  stats: LinkStats;
  busy?: boolean;
}) {
  return (
    <div
      aria-busy={busy}
      className={cn(
        "flex flex-col gap-6 transition-opacity",
        busy && "opacity-60",
      )}
    >
      <dl className="grid grid-cols-2 gap-3">
        <Metric
          label={`Clicks, ${rangeLabel(stats.range)}`}
          value={stats.total_clicks}
        />
        <Metric label="Unique visitors" value={stats.unique_visitors} />
      </dl>
      <ClicksOverTime stats={stats} />
      <div className="grid gap-6 sm:grid-cols-2">
        <BarList
          title="Top referrers"
          items={stats.referrers.map(({ domain, clicks }) => ({
            label: referrerName(domain),
            clicks,
          }))}
        />
        <BarList
          title="Top countries"
          items={stats.countries.map(({ code, clicks }) => ({
            label: countryName(code),
            clicks,
          }))}
        />
        <Donut
          title="Devices"
          items={stats.devices.map(({ type, clicks }) => ({
            label: type,
            clicks,
          }))}
        />
        <Donut
          title="Browsers"
          items={stats.browsers.map(({ name, clicks }) => ({
            label: name,
            clicks,
          }))}
        />
      </div>
    </div>
  );
}

function Metric({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-xl border p-3">
      <dt className="text-sm text-muted-foreground">{label}</dt>
      <dd className="font-heading text-2xl font-semibold tabular-nums">
        {formatNumber(value)}
      </dd>
    </div>
  );
}

function ChartHeading({ children }: { children: React.ReactNode }) {
  return <h3 className="text-sm font-medium">{children}</h3>;
}

function Empty() {
  return <p className="text-sm text-muted-foreground">{EMPTY_MESSAGE}</p>;
}

function ClicksOverTime({ stats }: { stats: LinkStats }) {
  const { timeseries } = stats;
  const busiest = timeseries.reduce(
    (best, day) => (day.clicks > best.clicks ? day : best),
    timeseries[0],
  );
  const summary =
    stats.total_clicks === 0 || !busiest
      ? `No clicks in the ${rangeLabel(stats.range)}`
      : `${formatNumber(stats.total_clicks)} clicks in the ${rangeLabel(stats.range)}, most on ${formatDay(busiest.date)} (${formatNumber(busiest.clicks)})`;

  return (
    <div className="flex flex-col gap-2">
      <ChartHeading>Clicks over time</ChartHeading>
      {stats.total_clicks === 0 ? (
        <Empty />
      ) : (
        <div role="img" aria-label={summary}>
          <ChartContainer
            config={clicksConfig}
            className="aspect-auto h-48 w-full"
          >
            <AreaChart
              data={timeseries}
              margin={{ left: 0, right: 8, top: 8 }}
              accessibilityLayer={false}
            >
              <CartesianGrid vertical={false} />
              <XAxis
                dataKey="date"
                tickLine={false}
                axisLine={false}
                minTickGap={24}
                tickFormatter={formatDay}
              />
              <YAxis
                width={32}
                tickLine={false}
                axisLine={false}
                allowDecimals={false}
              />
              <ChartTooltip
                content={
                  <ChartTooltipContent
                    labelFormatter={(value) => formatDay(String(value))}
                  />
                }
              />
              <Area
                dataKey="clicks"
                type="monotone"
                stroke="var(--color-clicks)"
                fill="var(--color-clicks)"
                fillOpacity={0.2}
                isAnimationActive={false}
              />
            </AreaChart>
          </ChartContainer>
        </div>
      )}
    </div>
  );
}

function BarList({ title, items }: { title: string; items: Breakdown }) {
  const max = Math.max(0, ...items.map((item) => item.clicks));
  return (
    <div className="flex flex-col gap-2">
      <ChartHeading>{title}</ChartHeading>
      {items.length === 0 ? (
        <Empty />
      ) : (
        <ul aria-label={title} className="flex flex-col gap-1.5">
          {items.map((item) => (
            <li key={item.label} className="relative rounded-md text-sm">
              <div
                aria-hidden="true"
                className="absolute inset-y-0 left-0 rounded-md bg-primary/15"
                style={{ width: `${max ? (item.clicks / max) * 100 : 0}%` }}
              />
              <div className="relative flex justify-between gap-3 px-2 py-1">
                <span className="truncate">{item.label}</span>
                <span className="font-medium tabular-nums">
                  {formatNumber(item.clicks)}
                </span>
              </div>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

function Donut({ title, items }: { title: string; items: Breakdown }) {
  const total = items.reduce((sum, item) => sum + item.clicks, 0);
  const config = Object.fromEntries(
    items.map((item, index) => [
      item.label,
      { label: item.label, color: COLORS[index % COLORS.length] },
    ]),
  ) satisfies ChartConfig;

  return (
    <div className="flex flex-col gap-2">
      <ChartHeading>{title}</ChartHeading>
      {items.length === 0 ? (
        <Empty />
      ) : (
        <div className="flex items-center gap-4">
          <div aria-hidden="true" className="size-28 shrink-0">
            <ChartContainer config={config} className="aspect-square h-28">
              <PieChart accessibilityLayer={false}>
                <Pie
                  data={items}
                  dataKey="clicks"
                  nameKey="label"
                  innerRadius={30}
                  outerRadius={52}
                  strokeWidth={2}
                  rootTabIndex={-1}
                  isAnimationActive={false}
                >
                  {items.map((item, index) => (
                    <Cell
                      key={item.label}
                      fill={COLORS[index % COLORS.length]}
                    />
                  ))}
                </Pie>
              </PieChart>
            </ChartContainer>
          </div>
          <ul
            aria-label={title}
            className="flex min-w-0 flex-col gap-1 text-sm"
          >
            {items.map((item, index) => (
              <li key={item.label} className="flex items-center gap-2">
                <span
                  aria-hidden="true"
                  className="size-2.5 shrink-0 rounded-full"
                  style={{ background: COLORS[index % COLORS.length] }}
                />
                <span className="truncate">{item.label}</span>
                <span className="ml-auto pl-2 font-medium tabular-nums">
                  {formatNumber(item.clicks)}
                </span>
                <span className="w-10 text-right text-muted-foreground tabular-nums">
                  {Math.round((item.clicks / total) * 100)}%
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  );
}

export function StatsChartsSkeleton() {
  return (
    <div
      aria-busy="true"
      aria-label="Loading analytics"
      className="flex flex-col gap-6"
    >
      <div className="grid grid-cols-2 gap-3">
        <Skeleton className="h-20" />
        <Skeleton className="h-20" />
      </div>
      <Skeleton className="h-48 w-full" />
      <div className="grid gap-6 sm:grid-cols-2">
        <Skeleton className="h-32" />
        <Skeleton className="h-32" />
      </div>
    </div>
  );
}
