import { expect, test, type Page } from "@playwright/test";
import {
  cdpMetrics, installRecorders, median, openJournal, percentile, readSamples, record, resetSamples,
  setFrameRecording, startCdp, waitForPaint,
} from "./helpers";

test.beforeEach(async ({ page }, testInfo) => {
  await installRecorders(page);
  await startCdp(page, testInfo);
});

/** Closes the creative drawer if it is open, so it does not cover the page. */
async function closeDrawer(page: Page) {
  const close = page.getByRole("button", { name: "Close creative drawer" });
  if (await close.isVisible()) await close.click();
}

async function addStickers(page: Page, count: number) {
  await page.getByRole("button", { name: "Stickers" }).click();
  const choices = page.locator(".sticker-grid button");
  const available = await choices.count();
  for (let index = 0; index < count; index += 1) await choices.nth(index % available).click();
  await closeDrawer(page);
  const sticker = page.locator(".journal-page .placed-sticker").last();
  await sticker.waitFor();
  // Let new stickers settle into undo history before anything moves.
  await page.waitForTimeout(600);
  return sticker;
}

async function measureDrag(page: Page, stickerCount: number) {
  await openJournal(page);
  const sticker = await addStickers(page, stickerCount);
  await sticker.scrollIntoViewIfNeeded();
  const box = (await sticker.boundingBox())!;
  const paper = (await page.locator(".journal-page").first().boundingBox())!;
  const cdp = await page.context().newCDPSession(page);
  await cdp.send("Performance.enable");

  const x = box.x + box.width / 2, y = box.y + box.height / 2;
  const range = Math.max(40, Math.min(160, paper.x + paper.width - x - box.width));
  const moves = 90;
  await page.mouse.move(x, y);
  await page.mouse.down();
  await resetSamples(page);
  await setFrameRecording(page, true);
  const before = await cdpMetrics(cdp);
  for (let step = 1; step <= moves; step += 1) {
    // One pointer move per frame, like a finger or mouse on a real screen.
    const t = step / moves;
    await page.mouse.move(x + Math.sin(t * Math.PI * 2) * range * 0.5 + range * 0.5 * t, y + Math.cos(t * Math.PI) * 30);
    await waitForPaint(page);
  }
  const after = await cdpMetrics(cdp);
  await setFrameRecording(page, false);
  await page.mouse.up();
  const { latencies, longTasks, frames } = await readSamples(page, "pointermove");

  expect(latencies.length).toBeGreaterThan(moves / 2);
  // Guard against measuring a drag that never moved anything.
  const moved = (await sticker.boundingBox())!;
  expect(Math.abs(moved.x - box.x) + Math.abs(moved.y - box.y)).toBeGreaterThan(10);
  return {
    moveToPaintP50: median(latencies),
    moveToPaintP95: percentile(latencies, 95),
    scriptMsPerMove: ((after.ScriptDuration - before.ScriptDuration) * 1000) / moves,
    layoutMsPerMove: ((after.LayoutDuration - before.LayoutDuration) * 1000) / moves,
    styleMsPerMove: ((after.RecalcStyleDuration - before.RecalcStyleDuration) * 1000) / moves,
    frameP95: percentile(frames, 95),
    longTasks: longTasks.length,
  };
}

test("drag a sticker across the page", async ({ page }, testInfo) => {
  record(testInfo, "drag", await measureDrag(page, 1));
});

test("drag a sticker on a busy page (12 stickers)", async ({ page }, testInfo) => {
  record(testInfo, "dragBusy", await measureDrag(page, 12));
});

test("type into the journal writing area", async ({ page }, testInfo) => {
  await openJournal(page);
  const writing = page.locator(".writing-area textarea").first();
  await writing.click();
  await page.keyboard.press("End");
  await resetSamples(page);
  const text = "Today I walked by the sea and wrote down three little joys. ".repeat(2);
  // 35 ms between keys is a fast typist; every key still gets its own frame.
  await page.keyboard.type(text, { delay: 35 });
  await waitForPaint(page);
  const { latencies, longTasks } = await readSamples(page, "keydown");
  expect(latencies.length).toBeGreaterThan(text.length / 2);
  await expect(writing).toHaveValue(new RegExp(`${text.trim().slice(-20)}`));
  record(testInfo, "typing", {
    keyToPaintP50: median(latencies),
    keyToPaintP95: percentile(latencies, 95),
    keyToPaintMax: Math.max(...latencies),
    longTasks: longTasks.length,
  });
});

test("save the journal", async ({ page }, testInfo) => {
  await openJournal(page);
  const writing = page.locator(".writing-area textarea").first();
  const save = page.getByRole("button", { name: /Save journal/ });
  const durations: number[] = [];
  await resetSamples(page);
  for (let run = 0; run < 5; run += 1) {
    await writing.fill(`Save run ${run} `.repeat(200));
    await waitForPaint(page);
    const started = Date.now();
    await save.click();
    await expect(save).toHaveAttribute("aria-label", /saved/, { timeout: 15_000 });
    durations.push(Date.now() - started);
  }
  const { latencies, longTasks } = await readSamples(page, "click");
  record(testInfo, "save", {
    saveToSavedP50: median(durations),
    saveToSavedMax: Math.max(...durations),
    clickToPaintP50: median(latencies),
    longTasks: longTasks.length,
  });
});

test("switch between pages", async ({ page }, testInfo) => {
  await openJournal(page);
  for (let index = 0; index < 5; index += 1) await page.getByRole("button", { name: "New page" }).click();
  await closeDrawer(page);
  const previous = page.getByRole("button", { name: "Previous page" });
  const next = page.getByRole("button", { name: "Next page" });
  for (let index = 0; index < 8; index += 1) {
    await page.waitForTimeout(1100);
    if (!(await previous.isEnabled())) break;
    await previous.click({ timeout: 5_000 });
  }
  await page.waitForTimeout(1100);
  await resetSamples(page);
  const durations: number[] = [];
  for (const button of [next, next, next, previous, previous, previous, next, next, previous, previous]) {
    if (!(await button.isEnabled())) continue;
    const handle = await button.elementHandle();
    // Measured inside the page: click, then wait frame by frame until the page content swaps.
    durations.push(await page.evaluate(element => new Promise<number>(resolve => {
      const paper = () => document.querySelector(".journal-page")?.textContent ?? "";
      const before = paper();
      const started = performance.now();
      (element as HTMLButtonElement).click();
      const check = () => {
        if (paper() !== before) {
          requestAnimationFrame(() => resolve(performance.now() - started));
          return;
        }
        if (performance.now() - started > 10_000) return resolve(Number.NaN);
        requestAnimationFrame(check);
      };
      requestAnimationFrame(check);
    }), handle));
    await waitForPaint(page);
    // The turned pages leave the screen two frames after the new page is ready.
    await page.waitForTimeout(100);
  }
  const { latencies, longTasks } = await readSamples(page, "click");
  expect(durations.length).toBeGreaterThan(3);
  expect(durations.every(Number.isFinite)).toBe(true);
  record(testInfo, "pageSwitch", {
    clickToPaintP50: median(latencies),
    clickToPaintP95: percentile(latencies, 95),
    // Includes the 900 ms page turn (PAGE_TURN_MS in page-turn-layer.tsx).
    clickToNewPageP50: median(durations),
    clickToNewPageMax: Math.max(...durations),
    longTasks: longTasks.length,
  });
});

/**
 * Builds a noisy camera-sized JPEG inside the page and returns it as base64.
 * Files are handed to the app with a DataTransfer in the page, not with
 * Playwright's setInputFiles: setInputFiles decodes the buffer with a script
 * running in the page, and that work showed up as a 1.2 s "long task" that
 * the app never did.
 */
async function makePhotos(page: Page, count: number) {
  return page.evaluate(async total => {
    const photos: File[] = [];
    for (let seed = 0; seed < total; seed += 1) {
      const canvas = document.createElement("canvas");
      canvas.width = 4032; canvas.height = 3024;
      const context = canvas.getContext("2d")!;
      const gradient = context.createLinearGradient(0, 0, canvas.width, canvas.height);
      gradient.addColorStop(0, `hsl(${seed * 40} 60% 60%)`);
      gradient.addColorStop(1, `hsl(${seed * 40 + 120} 50% 40%)`);
      context.fillStyle = gradient;
      context.fillRect(0, 0, canvas.width, canvas.height);
      for (let index = 0; index < 4000; index += 1) {
        context.fillStyle = `hsla(${(index * 37 + seed) % 360} 70% 50% / 0.35)`;
        context.fillRect((index * 7919) % canvas.width, (index * 104729) % canvas.height, 60, 60);
      }
      const blob = await new Promise<Blob>(resolve => canvas.toBlob(result => resolve(result!), "image/jpeg", 0.9));
      photos.push(new File([blob], `photo-${seed}.jpg`, { type: "image/jpeg" }));
    }
    (window as unknown as { __photos: File[] }).__photos = photos;
    return photos[0].size / 1024 / 1024;
  }, count);
}

/** Selects the first `count` prepared photos in the app's file input, as a user's gallery pick would. */
async function selectPhotos(page: Page, from: number, count: number) {
  await page.evaluate(([start, amount]) => {
    const transfer = new DataTransfer();
    (window as unknown as { __photos: File[] }).__photos.slice(start, start + amount).forEach(file => transfer.items.add(file));
    const input = document.querySelector<HTMLInputElement>('.tool-photos input[type="file"]')!;
    input.files = transfer.files;
    input.dispatchEvent(new Event("change", { bubbles: true }));
  }, [from, count]);
}

test("upload camera-sized photos", async ({ page }, testInfo) => {
  await openJournal(page);
  const photoMb = await makePhotos(page, 4);
  await page.getByRole("button", { name: "Photos" }).click();
  const photos = page.locator(".journal-page .placed-photo img");
  const visible = (count: number) => expect.poll(
    () => photos.evaluateAll((images, wanted) => images.length >= wanted && images.every(image => (image as HTMLImageElement).naturalWidth > 0), count),
    { timeout: 60_000, intervals: [50] },
  ).toBe(true);

  await page.waitForTimeout(500);
  await resetSamples(page);
  let started = Date.now();
  await selectPhotos(page, 0, 1);
  await visible(1);
  const onePhotoMs = Date.now() - started;

  started = Date.now();
  await selectPhotos(page, 1, 3);
  await visible(4);
  const threePhotosMs = Date.now() - started;
  await page.waitForTimeout(300);
  const { longTasks } = await readSamples(page);
  record(testInfo, "photoUpload", {
    onePhotoMs,
    threePhotosMs,
    photoMb,
    longestTaskMs: longTasks.length ? Math.max(...longTasks) : 0,
  });
});
