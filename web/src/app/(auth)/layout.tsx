export default function AuthLayout({ children }: LayoutProps<"/">) {
  return (
    <main className="flex flex-1 justify-center px-4 py-8 sm:items-center sm:py-12">
      {children}
    </main>
  );
}
