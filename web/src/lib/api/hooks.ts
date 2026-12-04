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

export type LinkPage = Schemas["LinkPage"];

export const linksQueryKey = ["links"] as const;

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
    mutationFn: (credential: string) =>
      unwrap(
        api.POST("/api/auth/google", { body: { google: { credential } } }),
      ),
    onSuccess: ({ email, has_password }) =>
      queryClient.setQueryData(meQueryKey, { email, has_password }),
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
