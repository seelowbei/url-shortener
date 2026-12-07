import {
  keepPreviousData,
  useMutation,
  useQuery,
  useQueryClient,
  type QueryClient,
} from "@tanstack/react-query";

import { api, unwrap } from "./client";
import { isUnauthenticated } from "./errors";
import { meQueryKey } from "./query-client";
import type { components } from "./schema";

type Schemas = components["schemas"];
export type User = Schemas["User"];
export type Credentials = Schemas["SessionCreate"]["session"];
export type SignupInput = Schemas["UserCreate"]["user"];
export type GoogleSession = Schemas["GoogleSession"];
export type PasswordChange = Schemas["PasswordChange"]["password_change"];
export type AccountConfirmation = Schemas["AccountDelete"]["account"];
export type PasswordResetRequest =
  Schemas["PasswordResetCreate"]["password_reset"];
export type PasswordReset = Schemas["PasswordResetUpdate"]["password_reset"];
export type Link = Schemas["Link"];
export type LinkInput = Schemas["LinkCreate"]["link"];
export type LinkUpdate = Schemas["LinkUpdate"]["link"];
export type LinkStats = Schemas["LinkStats"];
export type StatsRange = LinkStats["range"];

export type LinkPage = Schemas["LinkPage"];

export const linksQueryKey = ["links"] as const;

export function linkQueryKey(code: string) {
  return ["link", code] as const;
}

export function useMe() {
  return useQuery({
    queryKey: meQueryKey,
    queryFn: ({ signal }): Promise<User | null> =>
      unwrap(api.GET("/api/me", { signal })),
  });
}

export function useLinks(page: number) {
  return useQuery({
    queryKey: [...linksQueryKey, page],
    queryFn: ({ signal }) =>
      unwrap(api.GET("/api/links", { params: { query: { page } }, signal })),
    placeholderData: keepPreviousData,
  });
}

export function useLink(code: string) {
  return useQuery({
    queryKey: linkQueryKey(code),
    queryFn: ({ signal }) =>
      unwrap(
        api.GET("/api/links/{code}", { params: { path: { code } }, signal }),
      ),
  });
}

export const statsRanges = [
  "7d",
  "30d",
  "90d",
] as const satisfies readonly StatsRange[];

export function statsQueryKey(code: string, range: StatsRange) {
  return ["stats", code, range] as const;
}

export function useLinkStats(code: string, range: StatsRange) {
  return useQuery({
    queryKey: statsQueryKey(code, range),
    queryFn: ({ signal }) =>
      unwrap(
        api.GET("/api/links/{code}/stats", {
          params: { path: { code }, query: { range } },
          signal,
        }),
      ),
    staleTime: 60_000,
    retry: false,
    placeholderData: keepPreviousData,
  });
}

function optimisticLink(link: Link, update: LinkUpdate): Link {
  const next = { ...link };
  if (update.disabled !== undefined) {
    next.status = update.disabled
      ? "disabled"
      : link.status === "disabled"
        ? "active"
        : link.status;
  }
  if (update.analytics_enabled !== undefined)
    next.analytics_enabled = update.analytics_enabled;
  return next;
}

export function useUpdateLink(code: string) {
  const queryClient = useQueryClient();
  const queryKey = linkQueryKey(code);
  return useMutation({
    mutationFn: (link: LinkUpdate) =>
      unwrap(
        api.PATCH("/api/links/{code}", {
          params: { path: { code } },
          body: { link },
        }),
      ),
    onMutate: async (update) => {
      if (update.destination_url !== undefined) return { previous: undefined };
      await queryClient.cancelQueries({ queryKey });
      const previous = queryClient.getQueryData<Link>(queryKey);
      if (previous)
        queryClient.setQueryData(queryKey, optimisticLink(previous, update));
      return { previous };
    },
    onError: (_error, _update, context) => {
      if (context?.previous)
        queryClient.setQueryData(queryKey, context.previous);
    },
    onSuccess: (link) => queryClient.setQueryData(queryKey, link),
    onSettled: () => queryClient.invalidateQueries({ queryKey: linksQueryKey }),
  });
}

export function useDeleteLink(code: string) {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: () =>
      unwrap(api.DELETE("/api/links/{code}", { params: { path: { code } } })),
    onSuccess: () => {
      queryClient.removeQueries({ queryKey: linkQueryKey(code) });
      return queryClient.invalidateQueries({ queryKey: linksQueryKey });
    },
  });
}

export function useLogin() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (session: Credentials) =>
      unwrap(api.POST("/api/session", { body: { session } })),
    onSuccess: (user) => queryClient.setQueryData(meQueryKey, user),
  });
}

export function useSignup() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (user: SignupInput) =>
      unwrap(api.POST("/api/registrations", { body: { user } })),
    onSuccess: (user) => queryClient.setQueryData(meQueryKey, user),
  });
}

export function useGoogleLogin() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: ({
      credential,
      legalAccepted,
    }: {
      credential: string;
      legalAccepted: boolean;
    }) =>
      unwrap(
        api.POST("/api/auth/google", {
          body: { google: { credential, legal_accepted: legalAccepted } },
        }),
      ),
    onSuccess: ({ email, has_password, tracked_links_limit }) =>
      queryClient.setQueryData<User>(meQueryKey, {
        email,
        has_password,
        tracked_links_limit,
      }),
  });
}

function clearSession(queryClient: QueryClient) {
  // clear() would orphan mounted useMe observers, which then keep showing the old user.
  queryClient.removeQueries({
    predicate: (query) => query.queryKey[0] !== meQueryKey[0],
  });
  queryClient.setQueryData(meQueryKey, null);
}

export function useLogout() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: () => unwrap(api.DELETE("/api/session")),
    onSuccess: () => clearSession(queryClient),
    onError: (error) => {
      if (isUnauthenticated(error)) clearSession(queryClient);
    },
  });
}

export function useRequestPasswordReset() {
  return useMutation({
    mutationFn: (password_reset: PasswordResetRequest) =>
      unwrap(api.POST("/api/password_reset", { body: { password_reset } })),
  });
}

export function useResetPassword() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (password_reset: PasswordReset) =>
      unwrap(api.PATCH("/api/password_reset", { body: { password_reset } })),
    onSuccess: () => clearSession(queryClient),
  });
}

export function useDeleteAccount() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (account: AccountConfirmation) =>
      unwrap(api.DELETE("/api/me", { body: { account } })),
    onSuccess: () => clearSession(queryClient),
  });
}

export function useChangePassword() {
  return useMutation({
    mutationFn: (password_change: PasswordChange) =>
      unwrap(api.PATCH("/api/me/password", { body: { password_change } })),
  });
}

export function useCreateLink() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (link: LinkInput) =>
      unwrap(api.POST("/api/links", { body: { link } })),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: linksQueryKey }),
  });
}
