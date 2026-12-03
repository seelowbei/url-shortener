import type { Metadata } from "next";

import { ResetPassword } from "@/components/auth/reset-password";

export const metadata: Metadata = { title: "Reset password | URL Shortener" };

export default function ResetPasswordPage() {
  return <ResetPassword />;
}
