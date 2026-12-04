import AxeBuilder from "@axe-core/playwright";
import type { Page } from "@playwright/test";

import { expect, test } from "./test";

async function expectNoSeriousViolations(page: Page) {
  const { violations } = await new AxeBuilder({ page }).analyze();
  const serious = violations
    .filter(({ impact }) => impact === "serious" || impact === "critical")
    .map(({ id, help }) => `${id}: ${help}`);
  expect(serious).toEqual([]);
}

test("shorten, sign up, and see the new link on the dashboard", async ({
  page,
}) => {
  const runId = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const email = `e2e-${runId}@example.com`;
  const password = `e2e-password-${runId}`;
  const anonymousUrl = `https://example.com/e2e/${runId}/anonymous`;
  const dashboardUrl = `https://example.com/e2e/${runId}/dashboard`;

  await page.goto("/");
  await expectNoSeriousViolations(page);
  await page.getByRole("textbox", { name: "Long URL" }).fill(anonymousUrl);
  await page.getByRole("button", { name: "Shorten" }).click();
  await expect(page.getByText("Your short link")).toBeVisible();
  await expect(page.getByText(anonymousUrl)).toBeVisible();

  await page.getByRole("link", { name: "Sign up" }).click();
  await expect(page).toHaveURL(/\/signup/);
  await expectNoSeriousViolations(page);
  await page.getByRole("textbox", { name: "Email" }).fill(email);
  await page.getByLabel("Password").fill(password);
  await page.getByRole("button", { name: "Create account" }).click();

  await expect(page).toHaveURL(/\/dashboard/);
  await expect(
    page.getByRole("heading", { name: "Create your first link" }),
  ).toBeVisible();
  await expectNoSeriousViolations(page);

  await page.getByRole("textbox", { name: "Long URL" }).fill(dashboardUrl);
  await page.getByRole("button", { name: "Shorten" }).click();

  const table = page.getByRole("table");
  await expect(table.getByRole("cell", { name: dashboardUrl })).toBeVisible();
  await expect(table.getByText(anonymousUrl)).toHaveCount(0);
  await expectNoSeriousViolations(page);
});
