import { beforeEach, describe, expect, it } from "vitest";
import { getLocalMigrationSources, makeMigrationBackup, removeMigratedLocalCopies } from "@/lib/local-migration";
import { decryptBackup, encryptBackup } from "@/lib/local-backup";

describe("local journal migration safety", () => {
  beforeEach(() => localStorage.clear());

  it("detects a local journal and leaves it untouched before migration", async () => {
    localStorage.setItem("pin-paper-journal-books", JSON.stringify([{ id: "notes", title: "Notes", tone: "sage", label: "mine" }]));
    localStorage.setItem("pin-paper-journal-notes", JSON.stringify({ pages: [{ id: 1, title: "Local", note: "Keep me" }] }));
    const sources = await getLocalMigrationSources();
    expect(sources).toHaveLength(1);
    expect(sources[0].pages[0].note).toBe("Keep me");
    expect(localStorage.getItem("pin-paper-journal-notes")).not.toBeNull();
  });

  it("only removes copies recorded as completely migrated", async () => {
    localStorage.setItem("pin-paper-journal-books", JSON.stringify([{ id: "done", title: "Done", tone: "rose", label: "one" }, { id: "pending", title: "Pending", tone: "blue", label: "two" }]));
    localStorage.setItem("pin-paper-journal-done", "{}");
    localStorage.setItem("pin-paper-journal-pending", "{}");
    localStorage.setItem("pin-paper-cloud-migration-v1", JSON.stringify({ done: { cloudId: "cloud-done", complete: true }, pending: { cloudId: "cloud-pending", complete: false } }));
    expect(removeMigratedLocalCopies(["done", "pending"])).toBe(1);
    expect(localStorage.getItem("pin-paper-journal-done")).toBeNull();
    expect(localStorage.getItem("pin-paper-journal-pending")).toBe("{}");
    expect(JSON.parse(localStorage.getItem("pin-paper-journal-books") || "[]")).toHaveLength(1);
  });

  it("creates a portable migration backup that can be password-encrypted before download", async () => {
    localStorage.setItem("pin-paper-journal-books", JSON.stringify([{ id: "notes", title: "Notes", tone: "sage", label: "mine" }]));
    localStorage.setItem("pin-paper-journal-notes", JSON.stringify({ pages: [{ id: 1, note: "unpublished secret" }] }));
    const sources = await getLocalMigrationSources();
    const backup = makeMigrationBackup(sources);
    const encrypted = await encryptBackup(backup, "backup-password-123");

    expect(JSON.stringify(encrypted)).not.toContain("unpublished secret");
    await expect(decryptBackup(JSON.stringify(encrypted), "backup-password-123")).resolves.toEqual(backup);
    expect(localStorage.getItem("pin-paper-journal-notes")).toContain("unpublished secret");
  });

  it("keeps templates and vision board goals when a local journal is migrated", async () => {
    localStorage.setItem("pin-paper-journal-books", JSON.stringify([{ id: "dreams", title: "Dreams", tone: "rose", label: "2027" }]));
    localStorage.setItem("pin-paper-journal-dreams", JSON.stringify({ pages: [{ id: 1, pattern: "cork", template: "vision", templateTitle: "My 2027", templateLayout: { x: 6, y: 62, width: 88, height: 32 }, visionGoals: [{ id: 1, category: "travel", text: "Japan", done: false }, { id: "bad" }] }] }));
    const [page] = (await getLocalMigrationSources())[0].pages;
    expect(page).toMatchObject({ pattern: "cork", template: "vision", templateTitle: "My 2027", templateLayout: { y: 62 } });
    expect(page.visionGoals).toEqual([{ id: 1, category: "travel", text: "Japan", done: false }]);
  });

  it("keeps a pinned template pinned after migration", async () => {
    localStorage.setItem("pin-paper-journal-books", JSON.stringify([{ id: "habits", title: "Habits", tone: "sage", label: "daily" }]));
    localStorage.setItem("pin-paper-journal-habits", JSON.stringify({ pages: [{ id: 1, template: "habit", templateLocked: true }, { id: 2, template: "todo" }] }));
    const [source] = await getLocalMigrationSources();
    expect(source.pages.map(page => page.templateLocked)).toEqual([true, false]);
  });
});
