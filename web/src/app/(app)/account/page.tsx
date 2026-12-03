import type { Metadata } from "next";

import { AccountDetails } from "@/components/account/account-details";

export const instant = false;

export const metadata: Metadata = { title: "Account | URL Shortener" };

export default function AccountPage() {
  return <AccountDetails />;
}
