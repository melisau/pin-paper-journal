import { describe, expect, it } from "vitest";
import { backPageMatrix, foldPage, holdOnPaper, turnPath, turnZone, type Point } from "@/lib/page-curl";

const w = 400,
  h = 571;
const area = (polygon: Point[]) =>
  Math.abs(
    polygon.reduce((sum, a, index) => {
      const b = polygon[(index + 1) % polygon.length];
      return sum + a.x * b.y - b.x * a.y;
    }, 0) / 2,
  );
/** Points the finger could be at, far outside the page included. */
const pulls = [-1.4, -1, -0.6, -0.1, 0.3, 0.8, 1.3].flatMap((x) => [-0.5, 0.1, 0.6, 1, 1.5].map((y) => ({ x: x * w, y: y * h })));
const grips = [0, h * 0.4, h].map((y) => ({ x: w, y }));

describe("turning a page by hand", () => {
  it("never tears the page from the spine or loses a part of it", () => {
    for (const grip of grips)
      for (const pull of pulls) {
        const held = holdOnPaper(pull, grip, h),
          fold = foldPage(held, grip, w, h);
        if (!fold) continue;
        for (const y of [0, h])
          expect((0 - fold.middle.x) * fold.normal.x + (y - fold.middle.y) * fold.normal.y).toBeLessThan(0.1);
        expect(area(fold.lifted) + area(fold.flat)).toBeCloseTo(w * h - 2 * (1 - Math.PI / 4) * 100, -1);
        expect(fold.mirror(grip).x).toBeCloseTo(held.x);
        expect(fold.mirror(grip).y).toBeCloseTo(held.y);
      }
  });

  it("lays the back of the page without stretching it, and flat on the other side at the end", () => {
    const fold = foldPage({ x: 40, y: 430 }, { x: w, y: h }, w, h)!;
    for (const side of [1, -1] as const) {
      const [a, b, c, d] = backPageMatrix(fold, w, side, w);
      expect(a * d - b * c).toBeCloseTo(1);
    }
    const end = foldPage(turnPath(1, { x: w, y: h }, w, h), { x: w, y: h }, w, h)!;
    backPageMatrix(end, w, 1, w).forEach((value, index) => expect(value).toBeCloseTo([1, 0, 0, 1, 0, 0][index]));
    backPageMatrix(end, w, -1, w).forEach((value, index) => expect(value).toBeCloseTo([1, 0, 0, 1, w, 0][index]));
  });

  it("starts flat", () => {
    expect(foldPage(turnPath(0, { x: w, y: h }, w, h), { x: w, y: h }, w, h)).toBeNull();
  });

  it("keeps the turning edge narrow enough to leave the writing alone", () => {
    expect(turnZone(320)).toBe(28);
    expect(turnZone(500)).toBeCloseTo(42.5);
    expect(turnZone(900)).toBe(56);
  });
});
