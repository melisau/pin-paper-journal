import fs from "node:fs";
import path from "node:path";
import type { CDPSession, Page, TestInfo } from "@playwright/test";

/**
 * Shared helpers for the performance suite.
 *
 * The main metric is "input to next paint" (ms): the time from an input event's
 * timestamp to the end of the first frame rendered after it. It is measured in
 * the page itself (a capture listener on window, then requestAnimationFrame
 * followed by a MessageChannel task), so it includes the React handler, the
 * re-render, style, layout and paint, the same idea as Interaction to Next Paint.
 */

export const RESULTS_DIR = path.resolve(process.cwd(), "perf-results");

/** CPU slowdown per project, so mobile numbers approximate a mid-range phone. */
export function cpuRate(testInfo: TestInfo): number {
  return Number((testInfo.project.metadata as { cpuRate?: number } | undefined)?.cpuRate ?? 1);
}

export async function startCdp(page: Page, testInfo: TestInfo): Promise<CDPSession> {
  const cdp = await page.context().newCDPSession(page);
  await cdp.send("Performance.enable");
  const rate = cpuRate(testInfo);
  if (rate > 1) await cdp.send("Emulation.setCPUThrottlingRate", { rate });
  return cdp;
}

export async function cdpMetrics(cdp: CDPSession): Promise<Record<string, number>> {
  const { metrics } = await cdp.send("Performance.getMetrics");
  return Object.fromEntries(metrics.map(metric => [metric.name, metric.value]));
}

/** Installs the in-page recorders before any app script runs. */
export async function installRecorders(page: Page) {
  await page.addInitScript(() => {
    if (!sessionStorage.getItem("perf-storage-initialized")) {
      localStorage.clear();
      sessionStorage.setItem("perf-storage-initialized", "true");
    }
    type Sample = { type: string; latency: number };
    const w = window as unknown as {
      __perf: { samples: Sample[]; longTasks: number[]; frames: number[]; recordingFrames: boolean; cls: number; lcp: number };
    };
    w.__perf = { samples: [], longTasks: [], frames: [], recordingFrames: false, cls: 0, lcp: 0 };
    const afterNextPaint = (cb: () => void) => requestAnimationFrame(() => {
      const channel = new MessageChannel();
      channel.port1.onmessage = cb;
      channel.port2.postMessage(undefined);
    });
    // Only one pending measurement per event type, like the browser coalescing
    // pointer moves into one frame. Each sample is the oldest input in that frame.
    const pending = new Set<string>();
    for (const type of ["pointermove", "pointerdown", "pointerup", "keydown", "click", "input"]) {
      window.addEventListener(type, event => {
        if (pending.has(type)) return;
        pending.add(type);
        const start = event.timeStamp;
        afterNextPaint(() => {
          pending.delete(type);
          w.__perf.samples.push({ type, latency: performance.now() - start });
        });
      }, { capture: true, passive: true });
    }
    try {
      new PerformanceObserver(list => {
        for (const entry of list.getEntries()) w.__perf.longTasks.push(entry.duration);
      }).observe({ type: "longtask", buffered: true });
      new PerformanceObserver(list => {
        for (const entry of list.getEntries() as (PerformanceEntry & { value: number; hadRecentInput: boolean })[]) {
          if (!entry.hadRecentInput) w.__perf.cls += entry.value;
        }
      }).observe({ type: "layout-shift", buffered: true });
      new PerformanceObserver(list => {
        const entries = list.getEntries();
        w.__perf.lcp = entries[entries.length - 1].startTime;
      }).observe({ type: "largest-contentful-paint", buffered: true });
    } catch {
      // Observers are best effort.
    }
    let last = 0;
    const tick = (now: number) => {
      if (w.__perf.recordingFrames && last) w.__perf.frames.push(now - last);
      last = now;
      requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  });
}

export async function resetSamples(page: Page) {
  await page.evaluate(() => {
    const perf = (window as unknown as { __perf: { samples: unknown[]; longTasks: unknown[]; frames: unknown[] } }).__perf;
    perf.samples = []; perf.longTasks = []; perf.frames = [];
  });
}

export async function setFrameRecording(page: Page, on: boolean) {
  await page.evaluate(value => {
    (window as unknown as { __perf: { recordingFrames: boolean } }).__perf.recordingFrames = value;
  }, on);
}

export async function waitForPaint(page: Page) {
  await page.evaluate(() => new Promise<void>(resolve => requestAnimationFrame(() => setTimeout(resolve, 0))));
}

export async function readSamples(page: Page, type?: string) {
  return page.evaluate(kind => {
    const perf = (window as unknown as { __perf: { samples: { type: string; latency: number }[]; longTasks: number[]; frames: number[] } }).__perf;
    return {
      latencies: perf.samples.filter(sample => !kind || sample.type === kind).map(sample => sample.latency),
      longTasks: [...perf.longTasks],
      frames: [...perf.frames],
    };
  }, type);
}

export function percentile(values: number[], p: number): number {
  if (!values.length) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const index = Math.min(sorted.length - 1, Math.max(0, Math.ceil((p / 100) * sorted.length) - 1));
  return sorted[index];
}

export const median = (values: number[]) => percentile(values, 50);
export const round = (value: number) => Math.round(value * 10) / 10;

/** Appends one metric group to perf-results/<project>.json. */
export function record(testInfo: TestInfo, group: string, metrics: Record<string, number>) {
  fs.mkdirSync(RESULTS_DIR, { recursive: true });
  const file = path.join(RESULTS_DIR, `web-${testInfo.project.name}.json`);
  const current = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, "utf8")) : {};
  current[group] = Object.fromEntries(Object.entries(metrics).map(([key, value]) => [key, round(value)]));
  fs.writeFileSync(file, `${JSON.stringify(current, null, 2)}\n`);
  testInfo.annotations.push({ type: "perf", description: `${group}: ${JSON.stringify(current[group])}` });
}

/** Opens the default demo journal and waits until the page is interactive. */
export async function openJournal(page: Page) {
  await page.goto("/preview");
  await page.getByRole("button", { name: "Open My August Journal" }).click();
  await page.locator(".journal-page").first().waitFor();
  await waitForPaint(page);
}
