// Compares perf-results/*.json with perf/budgets.json, prints a table and,
// on GitHub Actions, writes it to the job summary. Exits 1 when a metric is
// over budget. A missing result file is reported but not a failure, so the web
// and mobile suites can run separately.
import fs from "node:fs";
import path from "node:path";

const budgets = JSON.parse(fs.readFileSync("perf/budgets.json", "utf8"));
const resultsDir = "perf-results";
const rows = [];
let failures = 0;

for (const [file, groups] of Object.entries(budgets)) {
  if (file.startsWith("$")) continue;
  const resultPath = path.join(resultsDir, `${file}.json`);
  if (!fs.existsSync(resultPath)) {
    rows.push(`| ${file} | – | – | – | – | not run |`);
    continue;
  }
  const results = JSON.parse(fs.readFileSync(resultPath, "utf8"));
  for (const [group, limits] of Object.entries(groups)) {
    if (group.startsWith("$")) continue;
    for (const [metric, rawLimit] of Object.entries(limits)) {
      const isFloor = typeof rawLimit === "object";
      const limit = isFloor ? rawLimit.min : rawLimit;
      const value = results[group]?.[metric];
      if (value === undefined) {
        rows.push(`| ${file} | ${group} | ${metric} | – | ${isFloor ? "≥ " : ""}${limit} | missing |`);
        failures += 1;
        continue;
      }
      if (isFloor) {
        const under = value < limit;
        if (under) failures += 1;
        rows.push(`| ${file} | ${group} | ${metric} | ${value} | ≥ ${limit} | ${under ? "❌ under" : "✅"} |`);
        continue;
      }
      const over = value > limit;
      if (over) failures += 1;
      const share = limit ? Math.round((value / limit) * 100) : 0;
      rows.push(`| ${file} | ${group} | ${metric} | ${value} | ${limit} | ${over ? "❌ over" : share >= 95 ? `⚠️ ${share}%` : `✅ ${share}%`} |`);
    }
  }
}

const table = [
  "## Performance budgets",
  "",
  "| Suite | Scenario | Metric | Result | Budget | Status |",
  "| --- | --- | --- | ---: | ---: | --- |",
  ...rows,
  "",
  failures ? `**${failures} metric(s) over budget or missing.**` : "All measured metrics are within budget.",
  "",
].join("\n");
console.log(table);
if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, table);
process.exitCode = failures ? 1 : 0;
