import { render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { GOOGLE_SCRIPT_SRC } from "@/lib/google";

import { GoogleButton } from "./google-button";

const google = vi.hoisted(() => ({
  clientId: vi.fn<() => string | null>(),
  scriptOutcome: "ready" as "ready" | "error",
  scriptSrc: vi.fn(),
}));

vi.mock("@/lib/google", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/google")>()),
  googleClientId: google.clientId,
}));

vi.mock("next/script", async () => {
  const { useEffect } = await import("react");
  return {
    default: function FakeScript(props: {
      src: string;
      onReady?: () => void;
      onError?: () => void;
    }) {
      useEffect(() => {
        google.scriptSrc(props.src);
        if (google.scriptOutcome === "ready") props.onReady?.();
        else props.onError?.();
      }, [props]);
      return null;
    },
  };
});

const accounts = {
  initialize: vi.fn(),
  renderButton: vi.fn((parent: HTMLElement) => {
    parent.innerHTML = "<button>Continue with Google</button>";
  }),
};

function renderButton(onCredential = vi.fn()) {
  render(
    <GoogleButton onCredential={onCredential}>
      <p>or</p>
    </GoogleButton>,
  );
  return onCredential;
}

describe("GoogleButton", () => {
  beforeEach(() => {
    google.clientId.mockReturnValue("client-id");
    google.scriptOutcome = "ready";
    google.scriptSrc.mockReset();
    accounts.initialize.mockClear();
    accounts.renderButton.mockClear();
    vi.stubGlobal("google", { accounts: { id: accounts } });
  });

  afterEach(() => vi.unstubAllGlobals());

  it("loads the script and renders Google's button with FedCM", () => {
    renderButton();

    expect(google.scriptSrc).toHaveBeenCalledWith(GOOGLE_SCRIPT_SRC);
    expect(accounts.initialize).toHaveBeenCalledWith(
      expect.objectContaining({
        client_id: "client-id",
        use_fedcm_for_button: true,
      }),
    );
    expect(accounts.renderButton).toHaveBeenCalledWith(
      expect.any(HTMLElement),
      expect.objectContaining({ text: "continue_with", theme: "outline" }),
    );
    expect(
      screen.getByRole("button", { name: "Continue with Google" }),
    ).toBeVisible();
    expect(screen.getByText("or")).toBeVisible();
  });

  it("passes the credential to onCredential", () => {
    const onCredential = renderButton();

    const [{ callback }] = accounts.initialize.mock.lastCall!;
    callback({ credential: "id-token" });

    expect(onCredential).toHaveBeenCalledWith("id-token");
  });

  it("renders nothing without a client ID for this origin", () => {
    google.clientId.mockReturnValue(null);

    renderButton();

    expect(google.scriptSrc).not.toHaveBeenCalled();
    expect(screen.queryByText("or")).toBeNull();
  });

  it("renders nothing when the script fails to load", () => {
    google.scriptOutcome = "error";
    vi.unstubAllGlobals();

    renderButton();

    expect(screen.queryByText("or")).toBeNull();
    expect(accounts.renderButton).not.toHaveBeenCalled();
  });
});
