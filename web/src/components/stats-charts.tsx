"use client";

import { Area, AreaChart, CartesianGrid, XAxis, YAxis } from "recharts";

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
        "grid gap-4 transition-opacity lg:grid-cols-12",
        busy && "opacity-60",
      )}
    >
      <dl className="grid grid-cols-2 gap-4 lg:col-span-3 lg:grid-cols-1">
        <Metric
          label={`Clicks, ${rangeLabel(stats.range)}`}
          value={stats.total_clicks}
        />
        <Metric label="Unique visitors" value={stats.unique_visitors} />
      </dl>
      <Panel className="lg:col-span-5">
        <ClicksOverTime stats={stats} />
      </Panel>
      <Panel className="lg:col-span-4">
        <BarList
          title="Top referrers"
          items={stats.referrers.map(({ domain, clicks }) => ({
            label: referrerName(domain),
            clicks,
          }))}
        />
      </Panel>
      <Panel className="lg:col-span-7">
        <BarList
          title="Top countries"
          items={stats.countries.map(({ code, clicks }) => ({
            label: countryName(code),
            clicks,
          }))}
        />
      </Panel>
      <Panel className="gap-8 lg:col-span-5">
        <Split
          title="Devices"
          items={stats.devices.map(({ type, clicks }) => ({
            label: type,
            clicks,
          }))}
        />
        <Split
          title="Browsers"
          items={stats.browsers.map(({ name, clicks }) => ({
            label: name,
            clicks,
          }))}
        />
      </Panel>
    </div>
  );
}

function Panel({
  className,
  children,
}: {
  className?: string;
  children: React.ReactNode;
}) {
  return (
    <div
      className={cn(
        "flex min-w-0 flex-col gap-3 rounded-2xl border bg-card p-5",
        className,
      )}
    >
      {children}
    </div>
  );
}

function Metric({ label, value }: { label: string; value: number }) {
  return (
    <div className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <dt className="text-sm font-medium text-muted-foreground">{label}</dt>
      <dd className="font-heading text-3xl font-bold tracking-tight tabular-nums">
        {formatNumber(value)}
      </dd>
    </div>
  );
}

function ChartHeading({ children }: { children: React.ReactNode }) {
  return <h3 className="text-sm font-semibold">{children}</h3>;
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
    <>
      <ChartHeading>Clicks over time</ChartHeading>
      {stats.total_clicks === 0 ? (
        <Empty />
      ) : (
        <div role="img" aria-label={summary} className="min-h-48 flex-1">
          <ChartContainer
            config={clicksConfig}
            className="aspect-auto h-full min-h-48 w-full"
          >
            <AreaChart
              data={timeseries}
              margin={{ left: 4, right: 4, top: 8 }}
              accessibilityLayer={false}
            >
              <defs>
                <linearGradient id="clicks-fill" x1="0" y1="0" x2="0" y2="1">
                  <stop
                    offset="0"
                    stopColor="var(--color-clicks)"
                    stopOpacity={0.35}
                  />
                  <stop
                    offset="1"
                    stopColor="var(--color-clicks)"
                    stopOpacity={0}
                  />
                </linearGradient>
              </defs>
              <CartesianGrid vertical={false} strokeDasharray="3 4" />
              <XAxis
                dataKey="date"
                tickLine={false}
                axisLine={false}
                minTickGap={32}
                tickFormatter={formatDay}
                fontSize={10}
              />
              <YAxis hide allowDecimals={false} />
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
                strokeWidth={2.5}
                fill="url(#clicks-fill)"
                fillOpacity={1}
                isAnimationActive={false}
              />
            </AreaChart>
          </ChartContainer>
        </div>
      )}
    </>
  );
}

function BarList({ title, items }: { title: string; items: Breakdown }) {
  const max = Math.max(0, ...items.map((item) => item.clicks));
  return (
    <div className="flex flex-col gap-3">
      <ChartHeading>{title}</ChartHeading>
      {items.length === 0 ? (
        <Empty />
      ) : (
        <ul aria-label={title} className="flex flex-col gap-1.5">
          {items.map((item, index) => (
            <li key={item.label} className="relative text-sm">
              <div
                aria-hidden="true"
                className="absolute inset-y-0 left-0 rounded-md bg-chart-1"
                style={{
                  width: `${max ? (item.clicks / max) * 100 : 0}%`,
                  opacity: Math.max(0.12, 0.42 - index * 0.07),
                }}
              />
              <div className="relative flex justify-between gap-3 px-2.5 py-1">
                <span className="truncate font-medium">{item.label}</span>
                <span className="font-bold tabular-nums">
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

function Split({ title, items }: { title: string; items: Breakdown }) {
  const total = items.reduce((sum, item) => sum + item.clicks, 0);
  const share = (clicks: number) => (total ? (clicks / total) * 100 : 0);
  const color = (index: number) => COLORS[index % COLORS.length];

  return (
    <div className="flex flex-col gap-3">
      <ChartHeading>{title}</ChartHeading>
      {items.length === 0 ? (
        <Empty />
      ) : (
        <>
          <div
            aria-hidden="true"
            className="flex h-2 gap-0.5 overflow-hidden rounded-full"
          >
            {items.map((item, index) => (
              <div
                key={item.label}
                style={{
                  width: `${share(item.clicks)}%`,
                  background: color(index),
                }}
              />
            ))}
          </div>
          <ul
            aria-label={title}
            className="flex flex-wrap gap-x-4 gap-y-1.5 text-xs text-muted-foreground"
          >
            {items.map((item, index) => (
              <li
                key={item.label}
                title={`${formatNumber(item.clicks)} clicks`}
                className="flex items-center gap-1.5"
              >
                <span
                  aria-hidden="true"
                  className="size-2 shrink-0 rounded-full"
                  style={{ background: color(index) }}
                />
                <span>{item.label}</span>
                <span className="font-medium text-foreground tabular-nums">
                  {Math.round(share(item.clicks))}%
                </span>
              </li>
            ))}
          </ul>
        </>
      )}
    </div>
  );
}

export function StatsChartsSkeleton() {
  return (
    <div
      aria-busy="true"
      aria-label="Loading analytics"
      className="grid gap-4 lg:grid-cols-12"
    >
      <div className="grid grid-cols-2 gap-4 lg:col-span-3 lg:grid-cols-1">
        <Skeleton className="h-28 rounded-2xl" />
        <Skeleton className="h-28 rounded-2xl" />
      </div>
      <Skeleton className="h-60 rounded-2xl lg:col-span-5" />
      <Skeleton className="h-60 rounded-2xl lg:col-span-4" />
    </div>
  );
}
