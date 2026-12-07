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
  iconOnly = false,
  className,
}: {
  value: string;
  label?: string;
  iconOnly?: boolean;
  className?: string;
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
    <Button
      type="button"
      variant={iconOnly ? "secondary" : "outline"}
      size={iconOnly ? "icon-sm" : "default"}
      aria-label={iconOnly ? label : undefined}
      title={iconOnly ? label : undefined}
      className={className}
      onClick={copy}
    >
      <Copy aria-hidden="true" />
      {!iconOnly && label}
    </Button>
  );
}
