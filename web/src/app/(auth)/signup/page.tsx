import type { Metadata } from "next";
import { Suspense } from "react";

import { AuthCardSkeleton } from "@/components/auth/form-parts";
import { SignupForm } from "@/components/auth/signup-form";
import { nextParam } from "@/lib/auth-next";

export const metadata: Metadata = { title: "Sign up | URL Shortener" };

async function SignupContent({ searchParams }: PageProps<"/signup">) {
  const { next } = await searchParams;
  return <SignupForm next={nextParam(next)} />;
}

export default function SignupPage(props: PageProps<"/signup">) {
  return (
    <Suspense fallback={<AuthCardSkeleton />}>
      <SignupContent {...props} />
    </Suspense>
  );
}
