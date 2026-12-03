import type { Metadata } from "next";
import { Suspense } from "react";

import { ForgotPasswordForm } from "@/components/auth/forgot-password-form";
import { AuthCardSkeleton } from "@/components/auth/form-parts";

export const metadata: Metadata = { title: "Forgot password | URL Shortener" };

async function ForgotPasswordContent({
  searchParams,
}: PageProps<"/forgot-password">) {
  const { email } = await searchParams;
  return (
    <ForgotPasswordForm
      email={(Array.isArray(email) ? email[0] : email) ?? ""}
    />
  );
}

export default function ForgotPasswordPage(
  props: PageProps<"/forgot-password">,
) {
  return (
    <Suspense fallback={<AuthCardSkeleton />}>
      <ForgotPasswordContent {...props} />
    </Suspense>
  );
}
