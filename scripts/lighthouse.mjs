// Runs Lighthouse (mobile and desktop presets) against a running preview
// server and writes perf-results/lighthouse.json. Lighthouse is fetched with
// npx at a pinned version so it does not join the app's dependencies.
//   node scripts/lighthouse.mjs [url]   (default http://127.0.0.1:3100/preview)
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { chromium } from "@playwright/test";

const LIGHTHOUSE = "lighthouse@12.8.2";
const url = process.argv[2] ?? "http://127.0.0.1:3100/preview";
const chromePath = process.env.CHROME_PATH ?? chromium.executablePath();
const runs = Number(process.env.LIGHTHOUSE_RUNS ?? 3);
const out = {};

const median = values => [...values].sort((a, b) => a - b)[Math.floor(values.length / 2)];

for (const preset of ["mobile", "desktop"]) {
  const samples = [];
  for (let run = 0; run < runs; run += 1) {
    const file = path.join(os.tmpdir(), `lighthouse-${preset}-${run}.json`);
    const args = ["--yes", LIGHTHOUSE, url, "--quiet", "--output=json", `--output-path=${file}`,
      "--only-categories=performance,accessibility,best-practices",
      "--chrome-flags=--headless=new --no-sandbox"];
    if (preset === "desktop") args.push("--preset=desktop");
    execFileSync("npx", args, { stdio: "inherit", env: { ...process.env, CHROME_PATH: chromePath } });
    const report = JSON.parse(fs.readFileSync(file, "utf8"));
    const audit = id => report.audits[id]?.numericValue ?? 0;
    samples.push({
      performanceScore: Math.round(report.categories.performance.score * 100),
      accessibilityScore: Math.round(report.categories.accessibility.score * 100),
      bestPracticesScore: Math.round(report.categories["best-practices"].score * 100),
      fcp: Math.round(audit("first-contentful-paint")),
      lcp: Math.round(audit("largest-contentful-paint")),
      tbt: Math.round(audit("total-blocking-time")),
      clsX1000: Math.round(audit("cumulative-layout-shift") * 1000),
      interactive: Math.round(audit("interactive")),
      totalKb: Math.round(audit("total-byte-weight") / 1024),
      unusedJsKb: Math.round((report.audits["unused-javascript"]?.details?.overallSavingsBytes ?? 0) / 1024),
    });
  }
  out[preset] = Object.fromEntries(Object.keys(samples[0]).map(key => [key, median(samples.map(sample => sample[key]))]));
  console.log(`Lighthouse ${preset} (median of ${runs}):`, out[preset]);
}

fs.mkdirSync("perf-results", { recursive: true });
fs.writeFileSync("perf-results/lighthouse.json", `${JSON.stringify(out, null, 2)}\n`);
