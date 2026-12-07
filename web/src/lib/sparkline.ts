export function sparklinePoints(
  values: number[],
  width: number,
  height: number,
): string {
  if (values.length === 0) return "";
  const max = Math.max(...values);
  const step = values.length > 1 ? width / (values.length - 1) : 0;
  return values
    .map((value, index) => {
      const x = values.length > 1 ? index * step : width / 2;
      const y = max > 0 ? height - (value / max) * height : height;
      return `${round(x)},${round(y)}`;
    })
    .join(" ");
}

function round(value: number) {
  return Math.round(value * 10) / 10;
}
