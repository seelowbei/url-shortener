"use client";

import { Copy } from "lucide-react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";

export const COPIED_MESSAGE = "Copied to clipboard.";
export const COPY_FAILED_MESSAGE =
  "Couldn't copy. Select the link and copy it yourself.";

export function CopyButton({
  value,
  label = "Copy",
}: {
  value: string;
  label?: string;
}) {
  async function copy() {
    try {
      await navigator.clipboard.writeText(value);
      toast.success(COPIED_MESSAGE);
    } catch {
      toast.error(COPY_FAILED_MESSAGE);
    }
  }

  return (
    <Button type="button" variant="outline" onClick={copy}>
      <Copy aria-hidden="true" />
      {label}
    </Button>
  );
}
