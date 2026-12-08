import { describe, expect, it } from "vitest";
import { formatPageCount, formatUpdated, sortBooks } from "@/lib/library-format";

const now = new Date(2026, 11, 8, 15, 0);

describe("library formatting", () => {
  it("formats page counts in both languages", () => {
    expect(formatPageCount("tr", 142)).toBe("142 sayfa");
    expect(formatPageCount("en", 1)).toBe("1 page");
    expect(formatPageCount("en", 24)).toBe("24 pages");
  });

  it("describes recent updates in words", () => {
    expect(formatUpdated("tr", new Date(2026, 11, 7, 23).toISOString(), now)).toBe("dün");
    expect(formatUpdated("en", new Date(2026, 11, 5).toISOString(), now)).toBe("3 days ago");
    expect(formatUpdated("en", new Date(2026, 11, 8, 1).toISOString(), now)).toBe("today");
    expect(formatUpdated("en", "nonsense", now)).toBe("");
  });

  it("sorts by update, creation or name, keeping undated journals last", () => {
    const books = [{ id: "a", title: "Zebra" }, { id: "b", title: "apple" }, { id: "c", title: "Mango" }];
    const stats = { a: { createdAt: "2026-01-01", updatedAt: "2026-03-01" }, b: { createdAt: "2026-02-01", updatedAt: "2026-02-02" } };
    expect(sortBooks(books, "updated", stats, "en").map(b => b.id)).toEqual(["a", "b", "c"]);
    expect(sortBooks(books, "created", stats, "en").map(b => b.id)).toEqual(["b", "a", "c"]);
    expect(sortBooks(books, "alphabetical", stats, "en").map(b => b.id)).toEqual(["b", "c", "a"]);
  });
});
