import { beforeEach, describe, expect, it, vi } from "vitest";
import type { PageData } from "@/lib/journal-model";

const mocks = vi.hoisted(() => ({ draft: vi.fn(), load: vi.fn(), loadMedia: vi.fn(), sync: vi.fn(), create: vi.fn() }));
vi.mock("@/lib/page-repository", () => ({ loadEncryptedPages: mocks.load, loadEncryptedPageMedia: mocks.loadMedia, syncEncryptedPages: mocks.sync }));
vi.mock("@/lib/cloud-drafts", () => ({ readCloudDraft: mocks.draft }));
vi.mock("@/lib/journal-repository", () => ({ createEncryptedJournal: mocks.create }));

import { importCloudBackup, makeCloudBackup } from "@/lib/cloud-backup";

const page: PageData = {
  id: "14ca2633-3490-48b2-90f5-5d53a537a27e", pageName: "Page 1", pageDate: "", title: "Memory", note: "Portable",
  placed: [], photos: [], drawingData: "", joys: [], joysVisible: true, pattern: "lined", paperColor: "#fff", font: "hand", fontSize: 18, textColor: "#555",
};
const book = { id: "old-journal", title: "Journal", tone: "sage", label: "notes" };

describe("cloud backups", () => {
  beforeEach(() => { vi.clearAllMocks(); mocks.draft.mockResolvedValue(null); mocks.loadMedia.mockImplementation(async (_key: CryptoKey, _journalId: string, value: PageData) => value); });

  it("exports decrypted page data in the validated backup format", async () => {
    mocks.load.mockResolvedValue({ pages: [page], updatedAt: "2026-09-14T10:00:00.000Z" });
    const backup = await makeCloudBackup([book], {} as CryptoKey);
    expect(backup).toMatchObject({ app: "pin-paper-journal", version: 1, books: [book] });
    expect(backup.journals[book.id]).toMatchObject({ pages: [{ title: "Memory", note: "Portable" }] });
  });

  it("backs up pending offline edits instead of the older cloud copy", async () => {
    mocks.load.mockResolvedValue({ pages: [page], updatedAt: "2026-09-14T10:00:00.000Z" });
    mocks.draft.mockResolvedValue({ version: 2, pages: [{ ...page, note: "Written offline" }], theme: "Blush", updatedAt: "2026-09-15T10:00:00.000Z", pendingSync: true });
    const backup = await makeCloudBackup([book], {} as CryptoKey);
    expect(backup.journals[book.id]).toMatchObject({ pages: [{ note: "Written offline" }] });
  });

  it("ignores a draft that is already synced", async () => {
    mocks.load.mockResolvedValue({ pages: [page], updatedAt: "2026-09-14T10:00:00.000Z" });
    mocks.draft.mockResolvedValue({ version: 2, pages: [{ ...page, note: "Old draft" }], theme: "Blush", updatedAt: "2026-09-15T10:00:00.000Z", pendingSync: false });
    const backup = await makeCloudBackup([book], {} as CryptoKey);
    expect(backup.journals[book.id]).toMatchObject({ pages: [{ note: "Portable" }] });
  });

  it("fails loudly when a photo is missing instead of reporting success", async () => {
    const broken = { ...page, photos: [{ id: "p", src: "", assetId: "a", x: 0, y: 0, width: 1, height: 1, rotation: 0 }] } as unknown as PageData;
    mocks.load.mockResolvedValue({ pages: [broken], updatedAt: "2026-09-14T10:00:00.000Z" });
    await expect(makeCloudBackup([book], {} as CryptoKey)).rejects.toThrow(/could not be opened/);
  });

  it("imports journals as new encrypted copies with fresh page IDs", async () => {
    mocks.create.mockResolvedValue({ ...book, id: "new-journal" });
    mocks.sync.mockResolvedValue(undefined);
    const backup = { app: "pin-paper-journal" as const, version: 1 as const, exportedAt: new Date().toISOString(), books: [book], journals: { [book.id]: { pages: [page] } } };
    const imported = await importCloudBackup({ backup, userId: "user", masterKey: {} as CryptoKey });
    expect(imported[0].id).toBe("new-journal");
    const uploadedPage = mocks.sync.mock.calls[0][0].pages[0] as PageData;
    expect(uploadedPage.id).not.toBe(page.id);
    expect(mocks.sync).toHaveBeenCalledWith(expect.objectContaining({ journalId: "new-journal", userId: "user" }));
  });

  it("imports vision board goals and drops malformed cards from the file", async () => {
    mocks.create.mockResolvedValue({ ...book, id: "new-journal" });
    mocks.sync.mockResolvedValue(undefined);
    const visionPage = { ...page, template: "vision", visionGoals: [{ id: 1, category: "love", text: "Weekly dates", done: true }, { text: "no id" }] };
    const backup = { app: "pin-paper-journal" as const, version: 1 as const, exportedAt: new Date().toISOString(), books: [book], journals: { [book.id]: { pages: [visionPage] } } };
    await importCloudBackup({ backup, userId: "user", masterKey: {} as CryptoKey });
    const uploadedPage = mocks.sync.mock.calls[0][0].pages[0] as PageData;
    expect(uploadedPage.template).toBe("vision");
    expect(uploadedPage.visionGoals).toEqual([{ id: 1, category: "love", text: "Weekly dates", done: true }]);
  });
});

