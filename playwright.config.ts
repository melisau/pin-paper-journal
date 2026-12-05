import { defineConfig, devices } from "@playwright/test";

// Safari (WebKit) projects are opt-in: `E2E_WEBKIT=1 npm run test:e2e -- --project=webkit-390`.
// CI runs them in their own job so the Chromium job stays fast.
const webkitProjects = process.env.E2E_WEBKIT
  ? [
      { name: "webkit-320", use: { ...devices["iPhone SE"], viewport: { width: 320, height: 568 } } },
      { name: "webkit-390", use: { ...devices["iPhone 13"] } },
    ]
  : [];

export default defineConfig({
  testDir: "./e2e",
  fullyParallel: true,
  forbidOnly: Boolean(process.env.CI),
  retries: process.env.CI ? 2 : 0,
  reporter: [["list"], ["html", { open: "never" }]],
  use: {
    baseURL: "http://127.0.0.1:3100",
    screenshot: "only-on-failure",
    trace: "retain-on-failure",
    video: "retain-on-failure",
  },
  projects: [
    { name: "mobile-320", use: { viewport: { width: 320, height: 568 }, isMobile: true, hasTouch: true } },
    { name: "mobile-390", use: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true } },
    { name: "mobile-430", use: { viewport: { width: 430, height: 932 }, isMobile: true, hasTouch: true } },
    ...webkitProjects,
  ],
});
