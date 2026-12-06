import { expect, test, type Page } from "@playwright/test";

// Replaces the colour-constant checks of scripts/verify-themes.mjs: these assert
// relationships (dark is darker than light, choice persists, paper keeps its colour),
// so a palette change does not break them.
const luminance = (css: string) => {
  const [r, g, b] = (css.match(/[\d.]+/g) ?? ["0", "0", "0"]).slice(0, 3).map(Number).map(v => v / 255).map(v => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const background = (page: Page, selector: string) => page.locator(selector).first().evaluate(el => getComputedStyle(el).backgroundColor);

test("theme choice changes the screen, persists and keeps journal paper unchanged", async ({ page }) => {
  const errors: string[] = [];
  page.on("pageerror", error => errors.push(error.message));
  await page.goto("/preview");
  await expect(page.locator(".library-screen")).toBeVisible();

  await page.getByRole("button", { name: "Light theme", exact: true }).first().click();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
  // Colours may animate; wait until they settle instead of reading mid-transition.
  await expect.poll(async () => luminance(await background(page, ".library-screen"))).toBeGreaterThan(0.5);
  const light = luminance(await background(page, ".library-screen"));

  await page.getByRole("button", { name: "Dark theme", exact: true }).first().click();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
  await expect.poll(async () => luminance(await background(page, ".library-screen"))).toBeLessThan(light - 0.2);

  await page.reload();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);

  const openPaper = async () => {
    await page.getByRole("button", { name: "Open My August Journal" }).click();
    const paper = page.locator(".journal-page").first();
    await expect(paper).toBeVisible();
    return paper.evaluate(el => getComputedStyle(el).backgroundColor);
  };
  const paperDark = await openPaper();
  // The theme is only chosen on the library/sign-in screens, so switch there and reopen.
  await page.goto("/preview");
  await page.getByRole("button", { name: "Light theme", exact: true }).first().click();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
  expect(await openPaper()).toBe(paperDark);
  expect(errors).toEqual([]);
});
