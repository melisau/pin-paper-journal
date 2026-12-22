import { expect, test, type Page } from "@playwright/test";

test.beforeEach(async ({ page }) => {
  await page.addInitScript(() => {
    if (!sessionStorage.getItem("e2e-storage-initialized")) {
      localStorage.clear();
      sessionStorage.setItem("e2e-storage-initialized", "true");
    }
  });
  await page.goto("/preview");
  await page.getByRole("button", { name: "Open My August Journal" }).click();
});

const live = (page: Page) => page.locator(".journal-page.active-leaf");
const picture = (page: Page) => live(page).locator(".page-picture img");
const note = (page: Page) => live(page).locator(".writing-area textarea");
const openPhotos = async (page: Page) => {
  await page.getByRole("button", { name: "Photos" }).click();
  await expect(page.locator(".picture-tools")).toBeVisible();
};

test("a page can be one picture, with a title, and get its writing back", async ({ page }) => {
  await note(page).fill("Still here under the picture");
  await openPhotos(page);
  await page.getByRole("button", { name: "Night" }).click();
  await expect(picture(page)).toBeVisible();
  await expect(note(page)).toBeHidden();

  // The picture covers the page to its edges.
  const [paper, box] = await Promise.all([live(page).boundingBox(), live(page).locator(".page-picture").boundingBox()]);
  expect(Math.abs(paper!.width - box!.width)).toBeLessThanOrEqual(1);
  expect(Math.abs(paper!.height - box!.height)).toBeLessThanOrEqual(1);

  await page.getByRole("button", { name: "Large title" }).click();
  const title = live(page).locator("textarea.journal-title");
  await expect(title).toBeVisible();
  await title.fill("Stars");

  await page.getByRole("button", { name: /Save|Saved quietly/ }).click();
  await page.reload();
  await page.getByRole("button", { name: "Open My August Journal" }).click();
  await expect(picture(page)).toBeVisible();
  await expect(live(page)).toHaveClass(/caption-title/);
  await expect(live(page).locator("textarea.journal-title")).toHaveValue("Stars");

  await openPhotos(page);
  await page.getByRole("button", { name: "Remove picture" }).click();
  await expect(picture(page)).toHaveCount(0);
  await expect(note(page)).toBeVisible();
  await expect(note(page)).toHaveValue("Still here under the picture");
});

test("my own picture fills the page, moves under the finger and turns back into a photo", async ({ page }) => {
  await openPhotos(page);
  await page.locator('.picture-tools input[type="file"]').setInputFiles({
    name: "wide.svg",
    mimeType: "image/svg+xml",
    buffer: Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="800"><rect width="800" height="800" fill="#123"/><rect x="800" width="800" height="800" fill="#eda"/></svg>'),
  });
  await expect(picture(page)).toBeVisible();
  const focus = () => picture(page).evaluate((image: HTMLElement) => parseFloat(image.style.objectPosition));
  expect(await focus()).toBe(50);
  await live(page).scrollIntoViewIfNeeded();
  const box = (await live(page).boundingBox())!;
  await page.mouse.move(box.x + box.width * 0.4, box.y + 60);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.4 + 60, box.y + 60, { steps: 6 });
  await page.mouse.up();
  await expect.poll(focus).toBeLessThan(45);
  await expect(page.locator(".turn-layer")).toHaveCount(0);

  await page.getByRole("button", { name: "Turn back into a photo" }).click();
  await expect(picture(page)).toHaveCount(0);
  await expect(live(page).locator(".placed-photo")).toHaveCount(1);
  await page.getByRole("button", { name: "Fill the page with this photo" }).click();
  await expect(picture(page)).toBeVisible();
  await expect(live(page).locator(".placed-photo")).toHaveCount(0);
});

test("a picture page turns like every other page", async ({ page }) => {
  await openPhotos(page);
  await page.getByRole("button", { name: "Bay" }).click();
  await expect(picture(page)).toBeVisible();
  await page.getByRole("button", { name: "New page" }).click();
  await expect(picture(page)).toHaveCount(0);
  await page.getByRole("button", { name: "Previous page" }).click();
  await expect(page.locator(".turn-layer .page-picture")).toHaveCount(1);
  await expect(picture(page)).toBeVisible();
  await expect(page.locator(".turn-layer")).toHaveCount(0);
});
