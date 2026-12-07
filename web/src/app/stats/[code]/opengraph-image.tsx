import { notFound } from "next/navigation";
import { ImageResponse } from "next/og";

import { DEFAULT_RANGE, getPublicStats } from "@/lib/api/public-stats";
import { sparklinePoints } from "@/lib/sparkline";
import { displayUrl, formatNumber } from "@/lib/utils";

export const alt = "Click stats for a short link";
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

const SPARKLINE = { width: 1040, height: 200 };
const COLORS = {
  background: "#0b0b14",
  foreground: "#f4f4f8",
  muted: "#9a9ab0",
  accent: "#a78bfa",
};

export default async function Image({
  params,
}: {
  params: Promise<{ code: string }>;
}) {
  const { code } = await params;
  let result;
  try {
    result = await getPublicStats(code, DEFAULT_RANGE);
  } catch {
    result = undefined;
  }
  if (result === null) notFound();

  const points = result
    ? sparklinePoints(
        result.stats.timeseries.map((day) => day.clicks),
        SPARKLINE.width,
        SPARKLINE.height,
      )
    : "";

  return new ImageResponse(
    <div
      style={{
        width: "100%",
        height: "100%",
        display: "flex",
        flexDirection: "column",
        justifyContent: "space-between",
        padding: 80,
        background: COLORS.background,
        color: COLORS.foreground,
      }}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 16 }}>
        <div style={{ fontSize: 32, color: COLORS.muted }}>Link stats</div>
        <div style={{ fontSize: 64, fontWeight: 700 }}>
          {result ? displayUrl(result.link.short_url) : code}
        </div>
        {result && (
          <div style={{ fontSize: 40, color: COLORS.accent }}>
            {`${formatNumber(result.stats.total_clicks)} clicks in the last 30 days`}
          </div>
        )}
      </div>
      {points && (
        <svg
          width={SPARKLINE.width}
          height={SPARKLINE.height}
          viewBox={`0 0 ${SPARKLINE.width} ${SPARKLINE.height}`}
        >
          <polyline
            points={points}
            fill="none"
            stroke={COLORS.accent}
            strokeWidth={6}
            strokeLinejoin="round"
            strokeLinecap="round"
          />
        </svg>
      )}
    </div>,
    size,
  );
}
