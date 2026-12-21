import { describe, expect, it } from "vitest";
import type { Photo } from "@/lib/journal-model";
import { photoSizePercent } from "@/lib/journal-layout";
import { addVisionGoal, arrangeCollage, MAX_VISION_GOALS, normalizeVisionGoals, pinVisionGoals, visionGoalColor, VISION_CATEGORY_DETAILS, VISION_TEMPLATE_LAYOUT } from "@/lib/vision-board";

const photo = (id: number, extra: Partial<Photo> = {}): Photo => ({ id, src: `data:image/jpeg;base64,${id}`, x: 50, y: 50, rotation: 0, framed: true, z: id, size: 180, shape: "square", ...extra });

describe("vision board goals", () => {
  it("keeps only well-formed goal cards from stored or imported data", () => {
    const goals = normalizeVisionGoals([
      { id: 1, category: "travel", text: "See Lisbon", done: true },
      { id: 2, category: "unknown", text: "Read more" },
      { id: "3", category: "love", text: "bad id" },
      null,
      { id: 4, category: "fun", text: "x".repeat(200), done: "yes" },
    ]);
    expect(goals).toEqual([
      { id: 1, category: "travel", text: "See Lisbon", done: true },
      { id: 2, category: "growth", text: "Read more", done: false },
      { id: 4, category: "fun", text: "x".repeat(80), done: false },
    ]);
    expect(normalizeVisionGoals("not a list")).toEqual([]);
  });

  it("keeps a goal's spot, width and colour, and pins the others when one is removed", () => {
    const [goal] = normalizeVisionGoals([{ id: 1, category: "love", text: "a", done: false, x: 30, y: 40, width: 500, color: "#ffffff" }, { id: 2, category: "fun", text: "b", done: false, color: "red" }]);
    expect(goal).toMatchObject({ x: 30, y: 40, width: 90, color: "#ffffff" });
    const goals = normalizeVisionGoals([{ id: 1, category: "love", text: "", done: false }, { id: 2, category: "fun", text: "", done: false }]);
    expect(goals[1]).not.toHaveProperty("color");
    expect(pinVisionGoals(goals).map(g => [g.x, g.y])).toEqual([[6, 20], [54, 20]]);
    expect(visionGoalColor(goals[1])).toBe(VISION_CATEGORY_DETAILS.fun.color);
  });

  it("adds empty cards with unique ids and stops at the board limit", () => {
    let goals = addVisionGoal([], "health", 10);
    goals = addVisionGoal(goals, "career", 10);
    expect(goals.map(goal => goal.id)).toEqual([10, 11]);
    expect(goals[1]).toEqual({ id: 11, category: "career", text: "", done: false, x: 54, y: 20 });
    const full = Array.from({ length: MAX_VISION_GOALS }, (_, index) => ({ id: index, category: "fun" as const, text: "", done: false }));
    expect(addVisionGoal(full, "love")).toBe(full);
  });
});

describe("collage layouts", () => {
  it.each(["grid", "scatter", "focus"] as const)("%s keeps every photo on the page and above the goal strip", layout => {
    const photos = Array.from({ length: 7 }, (_, index) => photo(index + 1));
    const arranged = arrangeCollage(photos, layout);
    expect(arranged.map(item => item.id)).toEqual(photos.map(item => item.id));
    for (const item of arranged) {
      const width = photoSizePercent(item.size);
      expect(item.x).toBeGreaterThanOrEqual(0);
      expect(item.x + width).toBeLessThanOrEqual(100.1);
      expect(item.y).toBeGreaterThanOrEqual(0);
      expect(item.y + width * 0.7).toBeLessThanOrEqual(VISION_TEMPLATE_LAYOUT.y + 1);
      expect(item.src).toBe(photos.find(original => original.id === item.id)!.src);
    }
  });

  it("lays a grid out without overlapping photos", () => {
    const arranged = arrangeCollage([photo(1), photo(2), photo(3), photo(4)], "grid");
    const boxes = arranged.map(item => ({ x: item.x, y: item.y, w: photoSizePercent(item.size), h: photoSizePercent(item.size) * 0.7 }));
    for (const [i, a] of boxes.entries()) for (const b of boxes.slice(i + 1))
      expect(a.x + a.w <= b.x || b.x + b.w <= a.x || a.y + a.h <= b.y || b.y + b.h <= a.y).toBe(true);
  });

  it("makes the first photo the large one in the focus layout", () => {
    const [first, ...rest] = arrangeCollage([photo(1), photo(2), photo(3)], "focus");
    for (const other of rest) expect(first.size).toBeGreaterThan(other.size);
  });

  it("leaves locked photos alone and stacks the arranged ones above them", () => {
    const locked = photo(1, { locked: true, x: 12, y: 70, z: 9, rotation: 15 });
    const arranged = arrangeCollage([locked, photo(2, { z: 1 }), photo(3, { z: 2 })], "scatter");
    expect(arranged[0]).toBe(locked);
    expect(arranged[1].z).toBeGreaterThan(9);
    expect(arranged[2].z).toBeGreaterThan(arranged[1].z);
  });

  it("returns the same list when there is nothing to arrange", () => {
    const photos = [photo(1, { locked: true })];
    expect(arrangeCollage(photos, "grid")).toBe(photos);
    expect(arrangeCollage([], "grid")).toEqual([]);
  });
});
