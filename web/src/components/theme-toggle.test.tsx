import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { ThemeToggle } from "./theme-toggle";

const themes = vi.hoisted(() => ({ theme: "dark", setTheme: vi.fn() }));
vi.mock("next-themes", () => ({ useTheme: () => themes }));

describe("ThemeToggle", () => {
  beforeEach(() => {
    themes.setTheme.mockReset();
  });

  it("marks the current theme and switches to another", async () => {
    const user = userEvent.setup();
    render(<ThemeToggle />);

    await user.click(screen.getByRole("button", { name: "Theme" }));
    expect(screen.getByRole("menuitemradio", { name: "Dark" })).toBeChecked();

    await user.click(screen.getByRole("menuitemradio", { name: "Light" }));
    expect(themes.setTheme).toHaveBeenCalledWith("light");
  });
});
