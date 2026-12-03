"use client";

import dynamic from "next/dynamic";

import { AuthCardSkeleton } from "@/components/auth/form-parts";

export const ResetPassword = dynamic(
  () =>
    import("@/components/auth/reset-password-form").then(
      (module) => module.ResetPasswordForm,
    ),
  { ssr: false, loading: () => <AuthCardSkeleton /> },
);
