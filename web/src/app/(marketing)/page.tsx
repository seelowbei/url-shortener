import { ShortenForm } from "@/components/shorten-form";

export default function Home() {
  return (
    <main className="flex flex-1 flex-col items-center justify-center gap-8 p-8">
      <div className="flex flex-col gap-2 text-center">
        <h1 className="text-3xl font-semibold tracking-tight">
          Shorten a link
        </h1>
        <p className="text-muted-foreground">
          Paste a long URL to get a short one you can share.
        </p>
      </div>
      <div className="w-full max-w-lg">
        <ShortenForm />
      </div>
    </main>
  );
}
