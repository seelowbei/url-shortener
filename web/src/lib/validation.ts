import { z } from "zod";

export const EMAIL_MAX_LENGTH = 254;
export const PASSWORD_MIN_LENGTH = 12;
export const PASSWORD_MAX_BYTES = 72;
export const URL_MAX_LENGTH = 2048;
export const ALIAS_PATTERN = /^[A-Za-z0-9_-]{3,30}$/;

function isWebUrl(value: string): boolean {
  try {
    const url = new URL(value);
    return (
      (url.protocol === "http:" || url.protocol === "https:") &&
      url.hostname !== ""
    );
  } catch {
    return false;
  }
}

function byteLength(value: string): number {
  return new TextEncoder().encode(value).length;
}

const requiredEmail = z.string().trim().min(1, "Enter your email address.");

export const loginSchema = z.object({
  email: requiredEmail,
  password: z.string().min(1, "Enter your password."),
});

const validEmail = requiredEmail
  .max(
    EMAIL_MAX_LENGTH,
    `Email address must be at most ${EMAIL_MAX_LENGTH} characters.`,
  )
  .pipe(z.email("Enter a valid email address."));

const newPassword = z
  .string()
  .min(1, "Choose a password.")
  .min(
    PASSWORD_MIN_LENGTH,
    `Password must be at least ${PASSWORD_MIN_LENGTH} characters.`,
  )
  .refine(
    (password) => byteLength(password) <= PASSWORD_MAX_BYTES,
    "Password is too long.",
  );

export const signupSchema = z.object({
  email: validEmail,
  password: newPassword,
});

export const forgotPasswordSchema = z.object({ email: validEmail });

export const resetPasswordSchema = z.object({ password: newPassword });

export const changePasswordSchema = z
  .object({
    current_password: z.string().min(1, "Enter your current password."),
    password: newPassword,
  })
  .refine((values) => values.password !== values.current_password, {
    path: ["password"],
    message: "New password must be different from your current password.",
  });

export const deleteAccountSchema = z.object({
  password: z.string().min(1, "Enter your password."),
});

function webUrl(emptyMessage: string) {
  return z
    .string()
    .trim()
    .min(1, emptyMessage)
    .max(URL_MAX_LENGTH, `URL must be at most ${URL_MAX_LENGTH} characters.`)
    .refine(isWebUrl, "Enter a full http:// or https:// URL.");
}

export const shortenSchema = z.object({
  url: webUrl("Enter a URL to shorten."),
  alias: z
    .string()
    .trim()
    .regex(
      ALIAS_PATTERN,
      "Alias must be 3 to 30 letters, digits, dashes or underscores.",
    )
    .or(z.literal("").transform(() => undefined))
    .optional(),
});

export const destinationSchema = z.object({
  destination_url: webUrl("Enter the destination URL."),
});

export type LoginValues = z.infer<typeof loginSchema>;
export type SignupValues = z.infer<typeof signupSchema>;
export type ForgotPasswordValues = z.infer<typeof forgotPasswordSchema>;
export type ResetPasswordValues = z.infer<typeof resetPasswordSchema>;
export type ChangePasswordValues = z.infer<typeof changePasswordSchema>;
export type DeleteAccountValues = z.infer<typeof deleteAccountSchema>;
export type ShortenInput = z.input<typeof shortenSchema>;
export type ShortenValues = z.output<typeof shortenSchema>;
export type DestinationValues = z.infer<typeof destinationSchema>;
