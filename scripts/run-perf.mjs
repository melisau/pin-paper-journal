// Runs the whole web performance suite against a production build:
//   1. client bundle and CSS sizes (needs `next build` with ENABLE_E2E_PREVIEW=1 first)
//   2. Playwright interaction and load measurements (perf/web)
//   3. Lighthouse mobile + desktop (skip with --no-lighthouse)
//   4. budget check against perf/budgets.json
// Results: perf-results/*.json. Extra arguments go to Playwright.
import { spawn } from "node:child_process";
import { once } from "node:events";
import fs from "node:fs";
import process from "node:process";
import { fileURLToPath } from "node:url";

const host = "127.0.0.1";
const port = "3100";
const previewUrl = `http://${host}:${port}/preview`;
const nextCli = fileURLToPath(new URL("../node_modules/next/dist/bin/next", import.meta.url));
const playwrightCli = fileURLToPath(new URL("../node_modules/@playwright/test/cli.js", import.meta.url));
const args = process.argv.slice(2);
const skipLighthouse = args.includes("--no-lighthouse");
const playwrightArgs = args.filter(arg => arg !== "--no-lighthouse");

async function run(command, commandArgs) {
  const child = spawn(command, commandArgs, { env: process.env, stdio: "inherit" });
  const [code] = await once(child, "exit");
  return code ?? 1;
}

fs.rmSync("perf-results", { recursive: true, force: true });
let failed = await run(process.execPath, ["scripts/check-bundle-size.mjs"]);

const server = spawn(process.execPath, [nextCli, "start", "--hostname", host, "--port", port], {
  env: { ...process.env, ENABLE_E2E_PREVIEW: "1" },
  stdio: ["ignore", "ignore", "inherit"],
});

async function waitForPreview() {
  const deadline = Date.now() + 120_000;
  while (Date.now() < deadline) {
    if (server.exitCode !== null) throw new Error(`Preview server exited with code ${server.exitCode}.`);
    try {
      if ((await fetch(previewUrl)).ok) return;
    } catch {
      // Still starting.
    }
    await new Promise(resolve => setTimeout(resolve, 200));
  }
  throw new Error("Timed out waiting for the preview server.");
}

try {
  await waitForPreview();
  failed ||= await run(process.execPath, [playwrightCli, "test", "--config", "perf/playwright.perf.config.ts", ...playwrightArgs]);
  if (!skipLighthouse) failed ||= await run(process.execPath, ["scripts/lighthouse.mjs", previewUrl]);
} catch (error) {
  console.error(error);
  failed = 1;
} finally {
  server.kill();
  await Promise.race([once(server, "exit"), new Promise(resolve => setTimeout(resolve, 5_000))]);
  if (server.exitCode === null) server.kill("SIGKILL");
}

const budget = await run(process.execPath, ["scripts/perf-check.mjs"]);
process.exitCode = failed || budget;
