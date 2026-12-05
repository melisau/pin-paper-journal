import { describe, expect, it } from "vitest";
import { mapWithConcurrency } from "@/lib/concurrency";

const tick = (ms: number) => new Promise(resolve => setTimeout(resolve, ms));

describe("mapWithConcurrency", () => {
  it("keeps input order and never runs more than the limit at once", async () => {
    let running = 0, peak = 0;
    const result = await mapWithConcurrency([30, 5, 20, 1, 10], 2, async (delay, index) => {
      running++; peak = Math.max(peak, running);
      await tick(delay);
      running--;
      return index * 10;
    });
    expect(result).toEqual([0, 10, 20, 30, 40]);
    expect(peak).toBe(2);
  });

  it("stops starting new work after a failure", async () => {
    const started: number[] = [];
    await expect(mapWithConcurrency([1, 2, 3, 4], 1, async item => {
      started.push(item);
      if (item === 2) throw new Error("upload failed");
      return item;
    })).rejects.toThrow("upload failed");
    expect(started).toEqual([1, 2]);
  });

  it("handles an empty list", async () => {
    await expect(mapWithConcurrency([], 3, async () => 1)).resolves.toEqual([]);
  });
});
