import { webcrypto } from "node:crypto";
import { beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { decryptJson, encryptJson, generateEncryptionKey } from "@/lib/crypto";
import type { PageData } from "@/lib/journal-model";

const mocks = vi.hoisted(() => ({
  key: null as CryptoKey | null,
  rows: [] as unknown[], rpc: vi.fn(), upload: vi.fn(), cleanup: vi.fn(), loadAsset: vi.fn(),
}));

vi.mock("@/lib/journal-repository", () => ({ getEncryptedJournalKey: vi.fn(async () => mocks.key) }));
vi.mock("@/lib/asset-repository", () => ({
  uploadEncryptedAsset: mocks.upload,
  cleanupUnreferencedAssets: mocks.cleanup,
  loadEncryptedAsset: mocks.loadAsset,
}));
vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({
  rpc: mocks.rpc,
  from: () => ({ select: () => ({ eq: () => ({ order: async () => ({ data: mocks.rows, error: null }) }) }) }),
}) }));

import { loadEncryptedPageMedia, loadEncryptedPages, syncEncryptedPages } from "@/lib/page-repository";

const makePage = (id: string | number, title: string): PageData => ({
  id, pageName: title, pageDate: "", title, note: `${title} secret`, placed: [], photos: [], drawingData: "", joys: [], joysVisible: true,
  pattern: "lined", paperColor: "#fffdf7", font: "hand", fontSize: 18, textColor: "#66564b",
});

beforeAll(() => {
  Object.defineProperty(globalThis, "crypto", { configurable: true, value: webcrypto });
  Object.defineProperty(globalThis, "btoa", { configurable: true, value: (value: string) => Buffer.from(value, "binary").toString("base64") });
  Object.defineProperty(globalThis, "atob", { configurable: true, value: (value: string) => Buffer.from(value, "base64").toString("binary") });
});

describe("encrypted page sync", () => {
  beforeEach(async () => {
    vi.clearAllMocks();
    mocks.key = await generateEncryptionKey();
    mocks.rpc.mockImplementation(async (name: string, args: { p_expected_revision?: number }) => name === "load_encrypted_journal_snapshot" ? { data: { revision: 4, pages: mocks.rows }, error: null } : { data: args.p_expected_revision! + 1, error: null });
    mocks.cleanup.mockResolvedValue(undefined);
    mocks.rows = [];
  });

  it("loads page metadata first and opens media only for a requested visible page", async () => {
    const first = makePage("14ca2633-3490-48b2-90f5-5d53a537a27e", "Loaded");
    const encrypted_payload = await encryptJson({
      ...first, id: undefined, photos: [{ id: 1, assetId: "photo-asset", x: 0, y: 0, rotation: 0, framed: false, z: 1, size: 100, shape: "square" }],
      drawingData: undefined, drawingAssetId: "drawing-asset",
    }, mocks.key!);
    mocks.rows = [{ id: first.id, encrypted_payload, position: 0, updated_at: "2026-09-14T12:00:00.000Z" }];
    mocks.loadAsset.mockImplementation(async (id: string) => id === "photo-asset" ? "blob:photo" : "blob:drawing");

    const loaded = await loadEncryptedPages({} as CryptoKey, "journal");
    expect(loaded.updatedAt).toBe("2026-09-14T12:00:00.000Z");
    expect(loaded.pages[0]).toMatchObject({ id: first.id, title: "Loaded", drawingData: "", photos: [{ assetId: "photo-asset", src: "" }] });
    expect(mocks.loadAsset).not.toHaveBeenCalled();
    const opened = await loadEncryptedPageMedia({} as CryptoKey, "journal", loaded.pages[0]);
    expect(opened).toMatchObject({ drawingData: "blob:drawing", photos: [{ src: "blob:photo" }] });
    expect(mocks.loadAsset.mock.calls.map(call => call[0])).toEqual(["photo-asset", "drawing-asset"]);
  });

  it("after a successful save sends only changed pages through the delta RPC", async () => {
    const pages = [makePage("14ca2633-3490-48b2-90f5-5d53a537a27e", "One"), makePage("24ca2633-3490-48b2-90f5-5d53a537a27e", "Two")];
    const base = { userId: "user", journalId: "delta-journal", masterKey: {} as CryptoKey };
    const first = await syncEncryptedPages({ ...base, pages, expectedRevision: 10 });
    expect(mocks.rpc.mock.calls[0][0]).toBe("sync_encrypted_pages");
    const edited = [pages[0], { ...pages[1], note: "changed" }];
    await syncEncryptedPages({ ...base, pages: edited, expectedRevision: first.revision });
    const [name, args] = mocks.rpc.mock.calls[1];
    expect(name).toBe("sync_encrypted_pages_delta");
    expect(args.p_order).toEqual([pages[0].id, pages[1].id]);
    expect(args.p_changed.map((page: { id: string }) => page.id)).toEqual([pages[1].id]);
    const third = await syncEncryptedPages({ ...base, pages: edited, expectedRevision: first.revision + 1 });
    expect(mocks.rpc.mock.calls[2][1].p_changed).toEqual([]);
    expect(third.revision).toBe(first.revision + 2);
    // A different starting revision (someone else saved) falls back to the full replace.
    await syncEncryptedPages({ ...base, pages: edited, expectedRevision: 99 });
    expect(mocks.rpc.mock.calls[3][0]).toBe("sync_encrypted_pages");
  });

  it("keeps the page usable and marks an encrypted photo when its object is missing", async () => {
    const page = makePage("14ca2633-3490-48b2-90f5-5d53a537a27e", "Still readable");
    const encrypted_payload = await encryptJson({
      ...page, id: undefined, photos: [{ id: 7, assetId: "missing", x: 0, y: 0, rotation: 0, framed: false, z: 1, size: 100, shape: "square" }], drawingData: undefined,
    }, mocks.key!);
    mocks.rows = [{ id: page.id, encrypted_payload, position: 0, updated_at: "2026-09-14T12:00:00.000Z" }];
    mocks.loadAsset.mockRejectedValue(new Error("object not found"));

    const loaded = await loadEncryptedPages({} as CryptoKey, "journal");
    const opened = await loadEncryptedPageMedia({} as CryptoKey, "journal", loaded.pages[0]);
    expect(loaded.pages[0].title).toBe("Still readable");
    expect(opened.photos[0]).toMatchObject({ src: "", loadError: "object not found" });
  });

  it("sends ordered encrypted records and removes pages absent from the batch through the RPC", async () => {
    const pages = [makePage(1, "Second"), makePage(2, "First")];
    const result = await syncEncryptedPages({ userId: "user", journalId: "journal", masterKey: {} as CryptoKey, pages, expectedRevision: 4 });
    const [, args] = mocks.rpc.mock.calls[0];

    expect(mocks.rpc).toHaveBeenCalledWith("sync_encrypted_pages", expect.any(Object));
    expect(args.p_pages.map((record: { position: number }) => record.position)).toEqual([0, 1]);
    expect(JSON.stringify(args.p_pages)).not.toContain("Second secret");
    await expect(decryptJson(args.p_pages[0].encrypted_payload, mocks.key!)).resolves.toMatchObject({ title: "Second", note: "Second secret" });
    expect(result.pages.every(page => typeof page.id === "string")).toBe(true);
    expect(result.revision).toBe(5);
    expect(args.p_expected_revision).toBe(4);
    expect(mocks.cleanup).not.toHaveBeenCalled();
  });

  it("uploads photos only and keeps the bounded drawing inside the encrypted page", async () => {
    mocks.upload.mockResolvedValueOnce("photo-asset");
    const page = makePage(1, "Media");
    page.photos = [{ id: 1, src: "data:image/jpeg;base64,plain", x: 0, y: 0, rotation: 0, framed: false, z: 1, size: 100, shape: "square", locked: true }];
    page.drawingData = "data:image/png;base64,drawing";
    page.template = "vision";
    page.templateLocked = true;
    page.visionGoals = [{ id: 7, category: "career", text: "Open a studio", done: false }];
    const progress = vi.fn();

    await syncEncryptedPages({ userId: "user", journalId: "journal", masterKey: {} as CryptoKey, pages: [page], expectedRevision: 0, onAssetProgress: progress });
    const payload = await decryptJson<Record<string, unknown>>(mocks.rpc.mock.calls[0][1].p_pages[0].encrypted_payload, mocks.key!);
    expect(payload).toMatchObject({ drawingData: page.drawingData, photos: [{ assetId: "photo-asset", locked: true }] });
    expect(payload).not.toHaveProperty("drawingAssetId");
    expect(payload).toMatchObject({ template: "vision", templateLocked: true, visionGoals: [{ id: 7, category: "career", text: "Open a studio" }] });
    expect(JSON.stringify(mocks.rpc.mock.calls[0][1])).not.toContain("data:image");
    expect(mocks.upload).toHaveBeenCalledTimes(1);
    expect(progress.mock.calls).toEqual([[0, 1], [1, 1]]);
    expect(mocks.cleanup).not.toHaveBeenCalled();
  });
  it("keeps page pictures and photo fields it does not know, but never device-only data", async () => {
    const page = makePage(1, "Picture");
    page.photos = [{ id: 1, src: "blob:local", loadError: "temporary", assetId: "photo-asset", x: 0, y: 0, rotation: 0, framed: false, z: 1, size: 100, shape: "square", fullPage: true, zoom: 1.5, focusX: 20, focusY: 80, caption: "title", captionColor: "#fdf8ee", ...({ frameStyle: "polaroid" } as object) }];
    await syncEncryptedPages({ userId: "user", journalId: "journal", masterKey: {} as CryptoKey, pages: [page], expectedRevision: 0 });
    const payload = await decryptJson<{ photos: Record<string, unknown>[] }>(mocks.rpc.mock.calls[0][1].p_pages[0].encrypted_payload, mocks.key!);
    expect(payload.photos).toEqual([{ id: 1, assetId: "photo-asset", x: 0, y: 0, rotation: 0, framed: false, z: 1, size: 100, shape: "square", fullPage: true, zoom: 1.5, focusX: 20, focusY: 80, caption: "title", captionColor: "#fdf8ee", frameStyle: "polaroid" }]);
  });
  it("uploads new photos in parallel and keeps each asset with its own photo", async () => {
    let running = 0, peak = 0;
    mocks.upload.mockImplementation(async ({ name }: { name: string }) => {
      running++; peak = Math.max(peak, running);
      await new Promise(resolve => setTimeout(resolve, name === "photo-1" ? 20 : 1));
      running--;
      return `asset-${name}`;
    });
    const photo = (id: number) => ({ id, src: `data:image/jpeg;base64,${id}`, x: 0, y: 0, rotation: 0, framed: false, z: 1, size: 100, shape: "square" as const });
    const first = makePage(1, "One"), second = makePage(2, "Two");
    first.photos = [photo(1), photo(2)];
    second.photos = [{ ...photo(3), assetId: "existing" }, photo(4)];
    const progress = vi.fn();

    const result = await syncEncryptedPages({ userId: "user", journalId: "journal", masterKey: {} as CryptoKey, pages: [first, second], expectedRevision: 0, onAssetProgress: progress });
    expect(peak).toBeGreaterThan(1);
    expect(peak).toBeLessThanOrEqual(3);
    expect(result.pages.map(page => page.photos.map(item => item.assetId))).toEqual([["asset-photo-1", "asset-photo-2"], ["existing", "asset-photo-4"]]);
    expect(progress.mock.calls.at(-1)).toEqual([3, 3]);
  });

  it("rejects a stale save without deleting any assets", async () => {
    mocks.rpc.mockResolvedValue({ data: null, error: { message: "journal_revision_conflict" } });
    await expect(syncEncryptedPages({ userId: "user", journalId: "journal", masterKey: {} as CryptoKey, pages: [makePage(1, "Offline")], expectedRevision: 0 })).rejects.toMatchObject({ name: "JournalSyncConflictError" });
    expect(mocks.cleanup).not.toHaveBeenCalled();
  });
  it("fails closed before uploading if the draft has no known base revision", async () => {
    await expect(syncEncryptedPages({ userId: "user", journalId: "journal", masterKey: {} as CryptoKey, pages: [], expectedRevision: undefined as unknown as number })).rejects.toMatchObject({ name: "JournalSyncConflictError" });
    expect(mocks.rpc).not.toHaveBeenCalled();
    expect(mocks.upload).not.toHaveBeenCalled();
  });
  it("preserves an unloaded drawing reference during an unrelated text edit", async () => {
    const page = { ...makePage(1, "Text edit"), drawingAssetId: "still-loading" };
    await syncEncryptedPages({ userId: "user", journalId: "journal", masterKey: {} as CryptoKey, pages: [page], expectedRevision: 0 });
    await expect(decryptJson(mocks.rpc.mock.calls[0][1].p_pages[0].encrypted_payload, mocks.key!)).resolves.toMatchObject({ drawingAssetId: "still-loading" });
  });
  it("does not create Storage files across repeated drawing edits and reopens the latest inline drawing", async () => {
    const page = makePage("14ca2633-3490-48b2-90f5-5d53a537a27e", "Sketch");
    for (let revision = 0; revision < 15; revision++) {
      page.drawingData = `data:image/webp;base64,${btoa(`stroke-${revision}`)}`;
      await syncEncryptedPages({ userId: "user", journalId: "journal", masterKey: {} as CryptoKey, pages: [page], expectedRevision: revision });
    }
    expect(mocks.upload).not.toHaveBeenCalled();
    const lastArgs = mocks.rpc.mock.calls.at(-1)![1];
    const last = (lastArgs.p_pages ?? lastArgs.p_changed)[0]; // later saves go through the delta RPC
    mocks.rows = [{ ...last, updated_at: "2026-10-22T00:00:00Z" }];
    const restored = await loadEncryptedPages({} as CryptoKey, "journal");
    expect(restored.pages[0].drawingData).toBe(page.drawingData);
    expect(restored.pages[0].drawingAssetId).toBeUndefined();
  });
});
