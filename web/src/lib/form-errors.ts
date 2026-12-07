import type { FieldValues, Path, UseFormSetError } from "react-hook-form";

import { ApiError } from "@/lib/api/errors";

export const SLOW_DOWN_MESSAGE = "Slow down — try again later.";
export const NETWORK_ERROR_MESSAGE =
  "Couldn't reach the server. Check your connection and try again.";
export const GENERIC_ERROR_MESSAGE = "Something went wrong. Try again.";

export function apiErrorMessage(error: unknown): string {
  if (!(error instanceof ApiError)) return GENERIC_ERROR_MESSAGE;
  if (error.status === 429) return SLOW_DOWN_MESSAGE;
  if (error.code === "network_error") return NETWORK_ERROR_MESSAGE;
  if (error.code === "invalid_credentials") return "Wrong email or password.";
  if (error.code === "tracking_limit_reached")
    return "You've reached your limit of links with analytics on. Turn it off on another link first.";
  if (error.code === "invalid_google_credential")
    return "Google sign-in failed. Try again.";
  if (error.code === "google_account_exists")
    return "An account with this email already exists. Log in with your password, or use Forgot password.";
  if (error.code === "google_unavailable")
    return "Google sign-in is unavailable right now. Use your email and password.";
  return GENERIC_ERROR_MESSAGE;
}

export function applyApiError<T extends FieldValues>(
  error: unknown,
  setError: UseFormSetError<T>,
  labels: Partial<Record<Path<T>, string>>,
) {
  const fields = error instanceof ApiError ? error.fields : null;
  let focused = false;
  let unmapped = !fields;

  for (const [name, messages] of Object.entries(fields ?? {})) {
    const label = labels[name as Path<T>];
    if (!label || messages.length === 0) {
      unmapped = true;
      continue;
    }
    setError(
      name as Path<T>,
      { type: "server", message: `${label} ${messages.join(" and ")}.` },
      { shouldFocus: !focused },
    );
    focused = true;
  }

  if (unmapped) {
    setError("root.server", {
      type: "server",
      message: apiErrorMessage(error),
    });
  }
}
