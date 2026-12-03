import type { Metadata } from "next";
import { Suspense } from "react";

import { AuthCardSkeleton } from "@/components/auth/form-parts";
import { LoginForm } from "@/components/auth/login-form";
import { nextParam } from "@/lib/auth-next";

export const metadata: Metadata = { title: "Log in | URL Shortener" };

async function LoginContent({ searchParams }: PageProps<"/login">) {
  const { next } = await searchParams;
  return <LoginForm next={nextParam(next)} />;
}

export default function LoginPage(props: PageProps<"/login">) {
  return (
    <Suspense fallback={<AuthCardSkeleton />}>
      <LoginContent {...props} />
    </Suspense>
  );
}
