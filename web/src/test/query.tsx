import { QueryClientProvider, type QueryClient } from "@tanstack/react-query";
import type { ReactNode } from "react";

import {
  createQueryClient,
  type UnauthenticatedOptions,
} from "@/lib/api/query-client";

export function createTestQueryClient(options: UnauthenticatedOptions = {}) {
  return createQueryClient({
    location: () => undefined,
    navigate: () => {},
    ...options,
  });
}

export function queryWrapper(queryClient: QueryClient) {
  return function Wrapper({ children }: { children: ReactNode }) {
    return (
      <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
    );
  };
}
