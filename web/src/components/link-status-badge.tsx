import { Badge } from "@/components/ui/badge";
import type { Link } from "@/lib/api/hooks";

const STATUS = {
  active: { label: "Active", variant: "secondary" },
  disabled: { label: "Disabled", variant: "outline" },
  flagged: { label: "Flagged", variant: "destructive" },
} as const;

export function LinkStatusBadge({ status }: { status: Link["status"] }) {
  const { label, variant } = STATUS[status];
  return <Badge variant={variant}>{label}</Badge>;
}
