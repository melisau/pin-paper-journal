import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const css = readFileSync("app/styles/tokens.css", "utf8");
const block = (selector: string) => css.slice(css.indexOf(selector)).match(/\{([^}]*)\}/)![1];
const read = (body: string) => Object.fromEntries([...body.matchAll(/--color-([a-z-]+):\s*(#[0-9a-f]{6})/gi)].map(m => [m[1], m[2]]));
const luminance = (hex: string) => {
  const [r, g, b] = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255).map(v => v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const ratio = (a: string, b: string) => { const [x, y] = [luminance(a), luminance(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };

// Text pairs must reach WCAG AA (4.5:1). Rose and sage are decorative colours (3:1 for icons).
const light = { ...read(block(":root {\n  --color-ivory")) };
const dark = { ...light, ...read(block(':root[data-theme="dark"] {\n  --color-ivory')) };
describe.each([["light", light], ["dark", dark]] as const)("brand tokens (%s)", (_, c) => {
  it.each([
    ["espresso", "ivory"], ["espresso", "paper"], ["muted", "ivory"], ["muted", "paper"],
    ["rose-strong", "ivory"], ["rose-strong", "paper"], ["on-rose", "rose-strong"],
  ])("%s on %s is at least 4.5:1", (fg, bg) => expect(ratio(c[fg], c[bg])).toBeGreaterThanOrEqual(4.5));
  it.each([["rose", "ivory"], ["rose", "paper"]])("icon colour %s on %s is at least 3:1", (fg, bg) => expect(ratio(c[fg], c[bg])).toBeGreaterThanOrEqual(3));
});
