import { cn } from "@/lib/utils";

export function Logo({ className }: { className?: string }) {
  return (
    <span className={cn("inline-flex items-center gap-2", className)}>
      <svg
        viewBox="0 11 64 42"
        fill="none"
        strokeWidth="8.5"
        strokeLinecap="round"
        aria-hidden="true"
        className="h-6 w-auto"
      >
        <path
          d="M27 16H21A16 16 0 0 0 21 48H27M22 32H42"
          className="stroke-brand"
        />
        <path
          d="M39 16H43A16 16 0 0 1 43 48H39"
          className="stroke-brand-accent"
        />
      </svg>
      <span className="font-heading text-xl font-bold tracking-tight">
        cellow
      </span>
    </span>
  );
}
