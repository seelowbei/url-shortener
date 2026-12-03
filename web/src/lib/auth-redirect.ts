export function isAppPath(pathname: string): boolean {
  return (
    pathname === "/dashboard" ||
    pathname.startsWith("/dashboard/") ||
    pathname.startsWith("/links/") ||
    pathname === "/account"
  );
}

const base = "http://next.invalid";

export function safeNextPath(value: string | null | undefined): string | null {
  if (
    !value ||
    !value.startsWith("/") ||
    /[\\\u0000-\u001f\u007f]/.test(value)
  ) {
    return null;
  }
  let url: URL;
  try {
    url = new URL(value, base);
  } catch {
    return null;
  }
  if (url.origin !== base) return null;
  return `${url.pathname}${url.search}${url.hash}`;
}

export function loginPath(next: string): string {
  const path = safeNextPath(next);
  return path ? `/login?next=${encodeURIComponent(path)}` : "/login";
}
