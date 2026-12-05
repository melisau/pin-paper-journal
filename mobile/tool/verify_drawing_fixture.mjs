// Checks test/fixtures/dart_drawing.txt (written by drawing_test.dart) with the
// web's own drawing validator and the PNG signature.
// Run from mobile/: node --experimental-strip-types tool/verify_drawing_fixture.mjs
import { readFileSync } from "node:fs";
import { validateInlineDrawing } from "../../lib/drawing-storage.ts";

const source = readFileSync(new URL("../test/fixtures/dart_drawing.txt", import.meta.url), "utf8").trim();
validateInlineDrawing(source); // throws when the web would refuse to save it
const bytes = Buffer.from(source.slice(source.indexOf(",") + 1), "base64");
if (bytes.subarray(1, 4).toString() !== "PNG") { console.error("MISMATCH: not a PNG"); process.exit(1); }
console.log("web accepts the Dart drawing");
