import { cn } from "@/lib/utils";

export function StatusPage({
  status,
  title,
  detail,
  tone = "brand",
  children,
}: {
  status: string;
  title: string;
  detail: string;
  tone?: "brand" | "accent";
  children?: React.ReactNode;
}) {
  return (
    <main className="flex flex-1 flex-col items-center justify-center gap-3 px-4 py-16 text-center">
      <p
        aria-hidden="true"
        className={cn(
          "font-heading text-7xl font-bold tracking-tighter",
          tone === "brand" ? "text-brand" : "text-brand-accent",
        )}
      >
        {status}
      </p>
      <h1 className="font-heading text-3xl font-semibold tracking-tight">
        {title}
      </h1>
      <p className="max-w-md text-balance text-muted-foreground">{detail}</p>
      {children && (
        <div className="mt-2 flex flex-wrap justify-center gap-3">
          {children}
        </div>
      )}
    </main>
  );
}
