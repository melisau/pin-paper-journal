import { act, renderHook } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { PageData } from "@/lib/journal-model";
import { samePageContent, usePageHistory } from "@/components/journal-editor/use-page-history";
import { usePageState } from "@/components/journal-editor/use-page-state";
import { resetEditablePage } from "@/components/journal-editor/editor-defaults";

const page = (note: string, drawingData = "data:image/webp;base64,AAAA"): PageData => ({ id: "page-1", ...resetEditablePage(), note, drawingData });

describe("samePageContent", () => {
  it("compares page fields by value or reference", () => {
    const a = page("hello");
    expect(samePageContent(a, { ...a })).toBe(true);
    expect(samePageContent(a, { ...a, note: "changed" })).toBe(false);
    expect(samePageContent(a, { ...a, placed: [...a.placed] })).toBe(false);
  });
});

describe("usePageHistory", () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it("records settled changes and restores them without copying the drawing", async () => {
    const restore = vi.fn();
    const first = page("one");
    const { result, rerender } = renderHook(({ current }) => usePageHistory(current, true, restore), { initialProps: { current: first } });
    await act(async () => { await Promise.resolve(); });
    expect(result.current.canUndo).toBe(false);

    const second = { ...first, note: "two" };
    rerender({ current: second });
    act(() => { vi.advanceTimersByTime(450); });
    expect(result.current.canUndo).toBe(true);

    act(() => result.current.undo());
    expect(restore).toHaveBeenLastCalledWith(first);
    expect(restore.mock.lastCall![0].drawingData).toBe(first.drawingData);
    expect(result.current.canRedo).toBe(true);

    act(() => result.current.redo());
    expect(restore).toHaveBeenLastCalledWith(second);
  });

  it("starts over when another page opens", async () => {
    const { result, rerender } = renderHook(({ current }) => usePageHistory(current, true, vi.fn()), { initialProps: { current: page("one") } });
    rerender({ current: { ...page("one"), note: "edited" } });
    act(() => { vi.advanceTimersByTime(450); });
    expect(result.current.canUndo).toBe(true);
    rerender({ current: { ...page("other"), id: "page-2" } });
    await act(async () => { await Promise.resolve(); });
    expect(result.current.canUndo).toBe(false);
  });
});

describe("usePageState", () => {
  it("gives stable setters that keep unchanged fields by reference", () => {
    const { result } = renderHook(() => usePageState(resetEditablePage));
    const { setNote, setPlaced } = result.current;
    const placed = result.current.page.placed;
    act(() => setNote("hello"));
    expect(result.current.page.note).toBe("hello");
    expect(result.current.page.placed).toBe(placed);
    expect(result.current.setNote).toBe(setNote);
    const before = result.current.page;
    act(() => setPlaced(items => items));
    expect(result.current.page).toBe(before);
  });
});

describe("blankPage", () => {
  it("starts empty and only keeps the current paper and writing style", async () => {
    const { blankPage, initialEditablePage } = await import("@/components/journal-editor/editor-defaults");
    const current = { ...initialEditablePage(), pageName: "Today", note: "kept on the old page", pattern: "grid", paperColor: "#11100f", font: "serif", fontSize: 22, textColor: "#fffaf0" };
    const page = blankPage(2, current);
    expect(page).toMatchObject({ pageName: "Page 2", title: "A fresh page…", note: "", placed: [], joys: [], pattern: "grid", paperColor: "#11100f", font: "serif", fontSize: 22, textColor: "#fffaf0" });
  });

  it("goes back to writing paper after a cork vision board page", async () => {
    const { blankPage, initialEditablePage } = await import("@/components/journal-editor/editor-defaults");
    const page = blankPage(3, { ...initialEditablePage(), pattern: "cork", paperColor: "#c99f73", textColor: "#3f2c20", font: "ink" });
    expect(page).toMatchObject({ pattern: "lined", paperColor: "#fffdf7", textColor: "#66564b", font: "ink", template: "free", visionGoals: [] });
  });
});
