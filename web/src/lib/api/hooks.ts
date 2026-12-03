import {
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

export function useMe() {
  return useQuery({
    queryKey: meQueryKey,
    queryFn: ({ signal }): Promise<User | null> =>
      unwrap(api.GET("/api/me", { signal })),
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
