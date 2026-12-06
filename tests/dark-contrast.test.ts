import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

const luminance = (hex: string) => {
  const [r, g, b] = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255).map(v => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const ratio = (a: string, b: string) => (Math.max(luminance(a), luminance(b)) + 0.05) / (Math.min(luminance(a), luminance(b)) + 0.05);

describe("dark theme contrast", () => {
  it("keeps the clear-decorations button readable on the dark drawer", () => {
    const css = readFileSync(join(process.cwd(), "app/styles/components/tool-drawer.css"), "utf8");
    const color = css.match(/:root\[data-theme="dark"\] \.clear-button\{color:(#[0-9a-f]{6})!important\}/)?.[1];
    expect(color).toBeDefined();
    expect(ratio(color!, "#382c2a")).toBeGreaterThanOrEqual(4.5);
  });
});
