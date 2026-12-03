import { render } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { ReactElement } from "react";

import { createTestQueryClient, queryWrapper } from "./query";

export function renderWithQuery(
  ui: ReactElement,
  client = createTestQueryClient(),
) {
  return {
    client,
    user: userEvent.setup(),
    ...render(ui, { wrapper: queryWrapper(client) }),
  };
}
