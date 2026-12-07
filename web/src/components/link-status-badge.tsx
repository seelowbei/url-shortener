import { Badge } from "@/components/ui/badge";
import type { Link } from "@/lib/api/hooks";
import { cn } from "@/lib/utils";

const STATUS = {
  active: { label: "Active", className: "bg-success text-success-foreground" },
  disabled: { label: "Disabled", className: "bg-muted text-muted-foreground" },
  flagged: {
    label: "Flagged",
    className: "bg-destructive/15 text-destructive",
  },
} as const;

export function LinkStatusBadge({ status }: { status: Link["status"] }) {
  const { label, className } = STATUS[status];
  return (
    <Badge
      className={cn("h-6 shrink-0 gap-1.5 px-2.5 whitespace-nowrap", className)}
    >
      <span aria-hidden="true" className="size-1.5 rounded-full bg-current" />
      {label}
    </Badge>
  );
}
