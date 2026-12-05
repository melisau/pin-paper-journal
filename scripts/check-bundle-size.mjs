// Measures the client bundle produced by `next build` and writes
// perf-results/bundle.json. Sizes are in KB; gzip and brotli show what
// actually travels over the network.
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";

const root = path.resolve(".next/static");
if (!fs.existsSync(root)) {
  console.error("No .next/static folder. Run `next build` first.");
  process.exit(1);
}

function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const full = path.join(dir, entry.name);
    return entry.isDirectory() ? walk(full) : [full];
  });
}

const totals = { js: { raw: 0, gzip: 0, brotli: 0, files: 0 }, css: { raw: 0, gzip: 0, brotli: 0, files: 0 } };
const largest = [];
for (const file of walk(root)) {
  const kind = file.endsWith(".js") ? "js" : file.endsWith(".css") ? "css" : null;
  if (!kind) continue;
  const buffer = fs.readFileSync(file);
  const gzip = zlib.gzipSync(buffer, { level: 9 }).length;
  const brotli = zlib.brotliCompressSync(buffer).length;
  Object.assign(totals[kind], {
    raw: totals[kind].raw + buffer.length,
    gzip: totals[kind].gzip + gzip,
    brotli: totals[kind].brotli + brotli,
    files: totals[kind].files + 1,
  });
  largest.push({ file: path.relative(root, file), kind, rawKb: buffer.length / 1024, gzipKb: gzip / 1024 });
}
largest.sort((a, b) => b.rawKb - a.rawKb);

const kb = value => Math.round((value / 1024) * 10) / 10;
const result = {
  jsRawKb: kb(totals.js.raw), jsGzipKb: kb(totals.js.gzip), jsBrotliKb: kb(totals.js.brotli), jsFiles: totals.js.files,
  cssRawKb: kb(totals.css.raw), cssGzipKb: kb(totals.css.gzip), cssBrotliKb: kb(totals.css.brotli), cssFiles: totals.css.files,
  largestChunkRawKb: Math.round((largest[0]?.rawKb ?? 0) * 10) / 10,
};
fs.mkdirSync("perf-results", { recursive: true });
fs.writeFileSync("perf-results/bundle.json", `${JSON.stringify({ bundle: result }, null, 2)}\n`);
console.log("Client bundle:", result);
console.log("Largest files:");
for (const item of largest.slice(0, 8)) console.log(`  ${item.kind.padEnd(3)} ${item.rawKb.toFixed(1).padStart(8)} KB raw ${item.gzipKb.toFixed(1).padStart(7)} KB gzip  ${item.file}`);
