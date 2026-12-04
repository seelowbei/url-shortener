import { test as base } from "@playwright/test";

export { expect } from "@playwright/test";

const bypassSecret = process.env.VERCEL_AUTOMATION_BYPASS_SECRET;

export const test = base.extend({
  context: async ({ context, baseURL }, provide) => {
    if (bypassSecret && baseURL) {
      await context.route(`${new URL(baseURL).origin}/**`, (route) =>
        route.continue({
          headers: {
            ...route.request().headers(),
            "x-vercel-protection-bypass": bypassSecret,
          },
        }),
      );
    }
    await provide(context);
  },
});
