export { cn } from "cn";

const dateTimeFormat = new Intl.DateTimeFormat(undefined, {
  dateStyle: "medium",
  timeStyle: "short",
});
const numberFormat = new Intl.NumberFormat();

export function formatDateTime(iso: string) {
  return dateTimeFormat.format(new Date(iso));
}

export function formatNumber(value: number) {
  return numberFormat.format(value);
}

export function displayUrl(url: string) {
  return url.replace(/^https?:\/\//, "");
}
