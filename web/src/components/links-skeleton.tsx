import { Skeleton } from "@/components/ui/skeleton";

export function LinksSkeleton() {
  return (
    <div
      aria-busy="true"
      aria-label="Loading links"
      className="flex flex-col gap-3"
    >
      {Array.from({ length: 5 }, (_, index) => (
        <Skeleton key={index} className="h-12 w-full" />
      ))}
    </div>
  );
}
