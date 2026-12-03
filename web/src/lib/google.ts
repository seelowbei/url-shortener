export const GOOGLE_SCRIPT_SRC = "https://accounts.google.com/gsi/client";

export const GOOGLE_ORIGINS = [
  "https://console.cellow.space",
  "https://console-staging.cellow.space",
  "http://localhost:3001",
];

export type GoogleButtonText = "continue_with" | "signin_with" | "signup_with";

type GoogleId = {
  initialize(options: {
    client_id: string;
    callback: (response: { credential: string }) => void;
    use_fedcm_for_button: boolean;
  }): void;
  renderButton(
    parent: HTMLElement,
    options: {
      type: "standard";
      theme: "outline" | "filled_black";
      size: "large";
      text: GoogleButtonText;
      shape: "rectangular";
      width: number;
    },
  ): void;
};

declare global {
  interface Window {
    google?: { accounts: { id: GoogleId } };
  }
}

export function googleClientId(origin: string): string | null {
  const clientId = process.env.NEXT_PUBLIC_GOOGLE_CLIENT_ID;
  return clientId && GOOGLE_ORIGINS.includes(origin) ? clientId : null;
}
