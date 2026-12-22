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

/** The live page only; pictures of pages exist while one is turning. */
const live = (page: Page) => page.locator(".journal-page.active-leaf");
const number = (page: Page) => live(page).locator(".companion-number");

async function addPages(page: Page, count: number) {
  for (let index = 0; index < count; index += 1) await page.getByRole("button", { name: "New page" }).click();
  await expect(number(page)).toHaveText(String(count + 1));
}

async function goTo(page: Page, index: number) {
  while (Number(await number(page).textContent()) > index) {
    const before = await number(page).textContent();
    await page.getByRole("button", { name: "Previous page" }).click();
    await expect(number(page)).not.toHaveText(before!);
    await expect(page.locator(".turn-layer")).toHaveCount(0);
  }
}

/** Pulls the outer edge of the open book sideways, as a hand would. */
async function pullEdge(page: Page, from: "right" | "left", share: number, height = 0.5) {
  const book = page.locator(".book-spread");
  await book.scrollIntoViewIfNeeded();
  const box = (await book.boundingBox())!;
  const x = from === "right" ? box.x + box.width - 8 : box.x + 8,
    y = Math.min(box.y + box.height * height, page.viewportSize()!.height - 20),
    way = from === "right" ? -1 : 1;
  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move(x + way * box.width * share * 0.5, y - 10, { steps: 6 });
  await expect(page.locator(".turn-layer")).toHaveCount(1);
  await page.mouse.move(x + way * box.width * share, y - 16, { steps: 8 });
  // Rest before letting go, so the result depends on the place and not on a flick.
  await page.waitForTimeout(250);
  await page.mouse.up();
}

test("a phone page turns by its edge, both ways, and falls back when let go early", async ({ page }) => {
  await addPages(page, 2);
  await goTo(page, 1);
  await pullEdge(page, "right", 0.85);
  await expect(number(page)).toHaveText("2");
  await expect(page.locator(".turn-layer")).toHaveCount(0);

  await pullEdge(page, "right", 0.15);
  await expect(page.locator(".turn-layer")).toHaveCount(0);
  await expect(number(page)).toHaveText("2");

  await pullEdge(page, "left", 0.85);
  await expect(number(page)).toHaveText("1");
});

test.describe("on a computer", () => {
  // The phone projects would otherwise draw the wide spread at three times the size.
  test.use({ viewport: { width: 1280, height: 900 }, deviceScaleFactor: 1, isMobile: false, hasTouch: false });

  test("a desktop spread turns by edge, corner and button", async ({ page }) => {
    await addPages(page, 4);
    await goTo(page, 1);
    await pullEdge(page, "right", 0.8);
    await expect(number(page)).toHaveText("3");
    await expect(page.locator(".turn-layer")).toHaveCount(0);

    await page.locator(".side-left .page-corner").click();
    await expect(page.locator(".turn-layer")).toHaveCount(1);
    await expect(number(page)).toHaveText("1");
    await expect(page.locator(".turn-layer")).toHaveCount(0);

    // Two quick presses turn two leaves.
    const next = page.getByRole("button", { name: "Next page" });
    await next.click();
    await next.click();
    await expect(number(page)).toHaveText("5");
  });
});

test("moving a sticker at the page edge and writing never turn the page", async ({ page }) => {
  await addPages(page, 1);
  await goTo(page, 1);
  await page.getByRole("button", { name: "Stickers" }).click();
  await page.locator(".sticker-grid button").first().click();
  await page.getByRole("button", { name: "Close creative drawer" }).click();
  const sticker = live(page).locator(".placed-sticker").last();
  await sticker.evaluate((element: HTMLElement) => {
    element.style.left = "86%";
    element.style.top = "30%";
  });
  await sticker.scrollIntoViewIfNeeded();
  const box = (await sticker.boundingBox())!;
  await page.mouse.move(box.x + box.width - 6, box.y + box.height / 2);
  await page.mouse.down();
  await page.mouse.move(box.x - 90, box.y + 20, { steps: 8 });
  await expect(page.locator(".turn-layer")).toHaveCount(0);
  await page.mouse.up();
  await expect.poll(() => sticker.evaluate((element: HTMLElement) => parseFloat(element.style.left))).toBeLessThan(75);

  const note = live(page).locator(".writing-area textarea");
  await note.fill("A line I am still writing");
  const noteBox = (await note.boundingBox())!;
  await page.mouse.move(noteBox.x + noteBox.width - 4, noteBox.y + 10);
  await page.mouse.down();
  await page.mouse.move(noteBox.x + 20, noteBox.y + 10, { steps: 6 });
  await page.mouse.up();
  await expect(page.locator(".turn-layer")).toHaveCount(0);
  await expect(number(page)).toHaveText("1");
});

test("writing survives a page turn", async ({ page }) => {
  await addPages(page, 1);
  await goTo(page, 1);
  await live(page).locator(".writing-area textarea").fill("Kept while the page turns");
  await pullEdge(page, "right", 0.85);
  await expect(number(page)).toHaveText("2");
  await expect(page.locator(".turn-layer")).toHaveCount(0);
  await page.getByRole("button", { name: "Previous page" }).click();
  await expect(live(page).locator(".writing-area textarea")).toHaveValue("Kept while the page turns");
});

test("with reduced motion pages change without an animation", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await addPages(page, 1);
  await page.getByRole("button", { name: "Previous page" }).click();
  await expect(number(page)).toHaveText("1", { timeout: 400 });
  await expect(page.locator(".turn-layer")).toHaveCount(0);
});
