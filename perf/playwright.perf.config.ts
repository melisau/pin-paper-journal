import { defineConfig } from "@playwright/test";

/**
 * Performance suite. Run with `npm run perf:web` (builds, starts `next start`
 * on port 3100 and runs these specs one at a time, so runs don't compete for CPU).
 * Results go to perf-results/web-<project>.json; `npm run perf:check` compares
 * them with perf/budgets.json.
 */
export default defineConfig({
  testDir: "./web",
  testMatch: /.*\.perf\.ts/,
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 120_000,
  reporter: [["list"]],
  use: {
    baseURL: "http://127.0.0.1:3100",
    trace: "off",
    video: "off",
    screenshot: "off",
  },
  projects: [
    { name: "desktop", use: { viewport: { width: 1280, height: 900 } }, metadata: { cpuRate: 1 } },
    // A mid-range phone: 4x slower CPU than the runner.
    { name: "mobile", use: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true, deviceScaleFactor: 3 }, metadata: { cpuRate: 4 } },
  ],
});
