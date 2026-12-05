import { expect, test } from "@playwright/test";
import { cdpMetrics, installRecorders, median, record, startCdp, waitForPaint } from "./helpers";

const RUNS = Number(process.env.PERF_RUNS ?? 3);

type ResourceSummary = { jsKb: number; cssKb: number; imgKb: number; jsRequests: number };

async function resourceBytes(page: import("@playwright/test").Page): Promise<ResourceSummary> {
  return page.evaluate(() => {
    const entries = performance.getEntriesByType("resource") as PerformanceResourceTiming[];
    const sum = (match: (entry: PerformanceResourceTiming) => boolean) =>
      entries.filter(match).reduce((total, entry) => total + (entry.encodedBodySize || entry.transferSize), 0) / 1024;
    const isJs = (entry: PerformanceResourceTiming) => entry.initiatorType === "script" || /\.js(\?|$)/.test(entry.name);
    const isCss = (entry: PerformanceResourceTiming) => /\.css(\?|$)/.test(entry.name);
    const isImg = (entry: PerformanceResourceTiming) => entry.initiatorType === "img" || /\.(png|jpe?g|webp|avif|svg)(\?|$)/.test(entry.name);
    return { jsKb: sum(isJs), cssKb: sum(isCss), imgKb: sum(isImg), jsRequests: entries.filter(isJs).length };
  });
}

test("cold load of /preview (library) and opening a journal", async ({ browser }, testInfo) => {
  const runs: Record<string, number>[] = [];
  for (let run = 0; run < RUNS; run += 1) {
    // A fresh context each run, so nothing comes from the HTTP cache.
    const { baseURL, viewport, isMobile, hasTouch, deviceScaleFactor } = testInfo.project.use;
    const context = await browser.newContext({ baseURL, viewport, isMobile, hasTouch, deviceScaleFactor });
    const page = await context.newPage();
    await installRecorders(page);
    const cdp = await startCdp(page, testInfo);
    const started = Date.now();
    await page.goto("/preview", { waitUntil: "load" });
    await expect(page.getByRole("button", { name: "Open My August Journal" })).toBeVisible();
    await waitForPaint(page);
    // Let LCP and long tasks settle.
    await page.waitForTimeout(500);
    const loadMs = Date.now() - started;
    const vitals = await page.evaluate(() => {
      const perf = (window as unknown as { __perf: { cls: number; lcp: number; longTasks: number[] } }).__perf;
      const paint = performance.getEntriesByName("first-contentful-paint")[0];
      const nav = performance.getEntriesByType("navigation")[0] as PerformanceNavigationTiming;
      return {
        fcp: paint?.startTime ?? 0,
        lcp: perf.lcp,
        cls: perf.cls,
        tbt: perf.longTasks.reduce((total, duration) => total + Math.max(0, duration - 50), 0),
        ttfb: nav.responseStart,
        domContentLoaded: nav.domContentLoadedEventEnd,
      };
    });
    const libraryBytes = await resourceBytes(page);
    const before = await cdpMetrics(cdp);

    const openStart = Date.now();
    await page.getByRole("button", { name: "Open My August Journal" }).click();
    await page.locator(".journal-page").first().waitFor();
    await waitForPaint(page);
    const openJournalMs = Date.now() - openStart;
    const after = await cdpMetrics(cdp);
    const editorBytes = await resourceBytes(page);

    runs.push({
      ...vitals,
      clsX1000: vitals.cls * 1000,
      loadMs,
      openJournalMs,
      openJournalScriptMs: (after.ScriptDuration - before.ScriptDuration) * 1000,
      libraryJsKb: libraryBytes.jsKb,
      libraryCssKb: libraryBytes.cssKb,
      libraryImgKb: libraryBytes.imgKb,
      libraryJsRequests: libraryBytes.jsRequests,
      editorJsKb: editorBytes.jsKb,
      editorCssKb: editorBytes.cssKb,
      jsHeapMb: after.JSHeapUsedSize / 1024 / 1024,
      domNodes: after.Nodes,
    });
    await context.close();
  }
  const keys = Object.keys(runs[0]);
  record(testInfo, "load", Object.fromEntries(keys.filter(key => key !== "cls").map(key => [key, median(runs.map(run => run[key]))])));
});
