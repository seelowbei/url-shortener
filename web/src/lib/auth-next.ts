import { safeNextPath } from "@/lib/auth-redirect";

const authPaths = ["/login", "/signup"];

export function nextParam(value: string | string[] | undefined): string | null {
  const path = safeNextPath(Array.isArray(value) ? value[0] : value);
  if (!path) return null;
  const pathname = new URL(path, "http://next.invalid").pathname;
  return authPaths.includes(pathname) ? null : path;
}

export function withNext(path: string, next: string | null): string {
  return next ? `${path}?next=${encodeURIComponent(next)}` : path;
}
