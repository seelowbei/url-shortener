import { LinksSkeleton } from "@/components/links-skeleton";
import { Skeleton } from "@/components/ui/skeleton";

export default function DashboardLoading() {
  return (
    <div className="flex flex-col gap-6">
      <Skeleton className="h-8 w-40" />
      <LinksSkeleton />
    </div>
  );
}
