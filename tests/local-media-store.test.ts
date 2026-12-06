import "fake-indexeddb/auto";
import { beforeEach, describe, expect, it } from "vitest";
import { externalizeLocalPages, gcLocalMedia, resolveLocalJournalText } from "@/lib/local-media-store";
import type { PageData } from "@/lib/journal-model";

const big = "data:image/png;base64," + "A".repeat(30_000);
const page = (src: string, drawingData = "") => ({
  id: "p1", pageName: "Page 1", pageDate: "", title: "T", note: "", placed: [], drawingData, joys: [], joysVisible: true, pattern: "lined", paperColor: "#fff", font: "hand", fontSize: 18, textColor: "#555",
  photos: [{ id: 1, src, x: 0, y: 0, width: 10, height: 10, rotation: 0 }],
}) as unknown as PageData;

describe("local media store", () => {
  beforeEach(() => localStorage.clear());

  it("moves big photos and drawings out of the stored journal and restores them", async () => {
    const stored = await externalizeLocalPages([page(big, big + "B")]);
    expect(stored[0].photos[0].src).toMatch(/^local-media:[0-9a-f]{64}$/);
    expect(stored[0].drawingData).toMatch(/^local-media:/);
    const text = JSON.stringify({ version: 1, pages: stored });
    expect(text.length).toBeLessThan(2000);
    const resolved = JSON.parse((await resolveLocalJournalText(text))!);
    expect(resolved.pages[0].photos[0].src).toBe(big);
    expect(resolved.pages[0].drawingData).toBe(big + "B");
  });

  it("keeps small images inline and passes plain journals through untouched", async () => {
    const small = page("data:image/png;base64,AAAA");
    expect(await externalizeLocalPages([small])).toEqual([small]);
    const text = JSON.stringify({ pages: [small] });
    expect(await resolveLocalJournalText(text)).toBe(text);
    expect(await resolveLocalJournalText(null)).toBeNull();
  });

  it("shows an empty photo instead of failing when a blob is gone", async () => {
    const text = JSON.stringify({ pages: [page("local-media:" + "0".repeat(64))] });
    expect(JSON.parse((await resolveLocalJournalText(text))!).pages[0].photos[0].src).toBe("");
  });

  it("garbage collection keeps referenced and fresh media", async () => {
    const stored = await externalizeLocalPages([page(big)]);
    localStorage.setItem("pin-paper-journal-x", JSON.stringify({ pages: stored }));
    await gcLocalMedia();
    expect(JSON.parse((await resolveLocalJournalText(localStorage.getItem("pin-paper-journal-x")))!).pages[0].photos[0].src).toBe(big);
  });
});
