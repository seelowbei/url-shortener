import { MutationCache, QueryCache, QueryClient } from "@tanstack/react-query";

import { isAppPath, loginPath } from "@/lib/auth-redirect";

import { ApiError, isUnauthenticated } from "./errors";

export const meQueryKey = ["me"] as const;

type CurrentLocation = Pick<Location, "pathname" | "search">;

export type UnauthenticatedOptions = {
  location?: () => CurrentLocation | undefined;
  navigate?: (url: string) => void;
};

function browserLocation(): CurrentLocation | undefined {
  return typeof window === "undefined" ? undefined : window.location;
}

function browserNavigate(url: string) {
  window.location.replace(url);
}

export function handleUnauthenticated(
  error: unknown,
  queryClient: QueryClient,
  {
    location = browserLocation,
    navigate = browserNavigate,
  }: UnauthenticatedOptions = {},
) {
  if (!isUnauthenticated(error)) return;
  queryClient.setQueryData(meQueryKey, null);
  const current = location();
  if (current && isAppPath(current.pathname)) {
    navigate(loginPath(`${current.pathname}${current.search}`));
  }
}

function shouldRetry(failureCount: number, error: unknown): boolean {
  if (error instanceof ApiError && error.status >= 400 && error.status < 500) {
    return false;
  }
  return failureCount < 3;
}

export function createQueryClient(options: UnauthenticatedOptions = {}) {
  const onError = (error: unknown) =>
    handleUnauthenticated(error, queryClient, options);
  const queryClient: QueryClient = new QueryClient({
    queryCache: new QueryCache({ onError }),
    mutationCache: new MutationCache({ onError }),
    defaultOptions: { queries: { retry: shouldRetry } },
  });
  return queryClient;
}
