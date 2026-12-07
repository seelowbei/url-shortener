export { cn } from "cn";

export const LOCALE = "en-US";

const dateFormat = new Intl.DateTimeFormat(LOCALE, { dateStyle: "medium" });
const numberFormat = new Intl.NumberFormat(LOCALE);

export function formatDate(iso: string) {
  return dateFormat.format(new Date(iso));
}

export function formatNumber(value: number) {
  return numberFormat.format(value);
}

export function displayUrl(url: string) {
  return url.replace(/^https?:\/\//, "");
}
