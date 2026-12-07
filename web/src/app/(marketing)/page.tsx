import { Home } from "@/components/home";
import { ShortenForm } from "@/components/shorten-form";

function Landing() {
  return (
    <main className="flex flex-1 flex-col items-center justify-center gap-8 px-4 py-16 sm:py-24">
      <div className="flex max-w-2xl flex-col items-center gap-5 text-center">
        <p className="inline-flex items-center gap-2 rounded-full border border-primary/25 bg-secondary px-3 py-1 text-sm font-medium text-secondary-foreground">
          <span
            aria-hidden="true"
            className="size-1.5 rounded-full bg-brand-accent"
          />
          Free short links. Sign up to keep them and see click stats.
        </p>
        <h1 className="text-4xl font-bold tracking-tight text-balance sm:text-6xl">
          Shorten a link
        </h1>
        <p className="text-lg text-muted-foreground">
          Paste a long URL to get a short one you can share. Links made without
          an account expire after 7 days.
        </p>
      </div>
      <div className="w-full max-w-2xl rounded-2xl border bg-card p-5 shadow-xl shadow-black/5 sm:p-6 dark:shadow-black/40">
        <ShortenForm />
      </div>
    </main>
  );
}

export default function HomePage() {
  return <Home landing={<Landing />} />;
}
