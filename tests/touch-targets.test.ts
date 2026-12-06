import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

const css = readFileSync(join(process.cwd(), "app/styles/components/library.css"), "utf8");

describe("cover dialog touch targets", () => {
  it("gives the close button and tabs a 44px target on touch screens", () => {
    const block = css.slice(css.indexOf("@media (pointer: coarse)"));
    expect(block).toMatch(/\.appearance-close\{width:44px;height:44px\}/);
    expect(block).toMatch(/\.appearance-tabs button,\.appearance-remove-cover\{min-height:44px\}/);
  });
});
