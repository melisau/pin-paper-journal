import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { VISION_CATEGORIES } from "@/lib/journal-model";
import { CORK_PAPER, MAX_VISION_GOAL_LENGTH, MAX_VISION_GOALS, VISION_CATEGORY_DETAILS, VISION_TEMPLATE_LAYOUT, normalizeVisionGoals } from "@/lib/vision-board";

// mobile/test/page_templates_test.dart writes these pages with the Flutter app's code.
// eslint-disable-next-line @typescript-eslint/no-explicit-any -- the fixture is free-form JSON from the Dart tests
// eslint-disable-next-line @typescript-eslint/no-explicit-any -- the fixture is free-form JSON from the Dart tests
const pages = JSON.parse(readFileSync(join(process.cwd(), "mobile/test/fixtures/dart_templates.json"), "utf8")) as Record<string, any>[];
const page = (template: string) => pages.find((p) => p.template === template)!;

describe("template pages written by the mobile app", () => {
  it("keeps fields it does not know", () => {
    for (const p of pages) expect(p.visionBoard).toBe("web-only");
  });
  it("habit tracker ticks are booleans", () => {
    const { trackerChecks } = page("habit");
    expect(trackerChecks).toHaveLength(35);
    expect(trackerChecks.every((v: unknown) => typeof v === "boolean")).toBe(true);
    expect(trackerChecks[0] && trackerChecks[34]).toBe(true);
  });
  it("mood entries have a marker and a hex colour, holes are null", () => {
    const { moodEntries } = page("mood");
    expect(moodEntries).toHaveLength(31);
    for (const e of moodEntries) if (e !== null) { expect(e.color).toMatch(/^#[0-9a-f]{6}$/); expect(typeof e.marker).toBe("string"); }
  });
  it("weekly notes are seven short strings", () => {
    const { weeklyNotes } = page("weekly");
    expect(weeklyNotes).toHaveLength(7);
    for (const n of weeklyNotes) expect(typeof n === "string" && n.length <= 120).toBe(true);
  });
  it("vision board matches the web's layout, paper and goal rules", () => {
    const v = page("vision");
    expect(v.templateLayout).toEqual(VISION_TEMPLATE_LAYOUT);
    expect({ pattern: v.pattern, paperColor: v.paperColor, textColor: v.textColor }).toEqual(CORK_PAPER);
    expect(v.joysVisible).toBe(false);
    expect(normalizeVisionGoals(v.visionGoals)).toEqual(v.visionGoals);
    expect(v.visionGoals.length).toBeLessThanOrEqual(MAX_VISION_GOALS);
    for (const g of v.visionGoals) {
      expect(g.text.length).toBeLessThanOrEqual(MAX_VISION_GOAL_LENGTH);
      expect(VISION_CATEGORIES).toContain(g.category);
      expect(VISION_CATEGORY_DETAILS[g.category as keyof typeof VISION_CATEGORY_DETAILS]).toBeTruthy();
    }
  });
});
