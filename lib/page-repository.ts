import { loadEncryptedAsset, uploadEncryptedAsset } from "@/lib/asset-repository";
import { decryptJson, encryptJson, type EncryptedValue } from "@/lib/crypto";
import { getEncryptedJournalKey } from "@/lib/journal-repository";
import type { PageData } from "@/lib/journal-model";
import { createClient } from "@/lib/supabase/client";
import { JournalSyncConflictError, validRevision } from "@/lib/sync-conflict";
import { prepareInlineDrawing } from "@/lib/drawing-storage";
import { JournalStorageLimitError } from "@/lib/storage-errors";
import { mapWithConcurrency } from "@/lib/concurrency";

/** Photo uploads that may run at once while saving; each is one encrypted file of at most ~2 MB. */
const UPLOAD_CONCURRENCY = 3;
/** Pages prepared and encrypted at once; bounded because a legacy drawing may need a canvas to re-encode. */
const PAGE_CONCURRENCY = 4;

type PageRow = { id: string; encrypted_payload: EncryptedValue; position: number; updated_at: string };
type PersistedPhoto = Omit<PageData["photos"][number], "src" | "loadError"> & { src?: never; loadError?: never };
type PersistedPage = Omit<PageData, "id" | "photos" | "drawingData"> & {
  photos: PersistedPhoto[];
  drawingData?: string;
  drawingAssetId?: string;
};

/**
 * What the server holds after our last successful save, per journal. When the next
 * save starts from that exact revision only pages whose content changed are encrypted
 * and sent (AES-GCM is randomised, so we compare plaintext fingerprints, not ciphertext).
 */
const savedState = new Map<string, { revision: number; fingerprints: Map<string, string> }>();

function fail(error: { message: string } | null) {
  if (error?.message.includes("encrypted_storage_quota_exceeded")) throw new JournalStorageLimitError();
  if (error?.message.includes("encrypted_page_too_large")) throw new JournalStorageLimitError("This page is too large to save. Move some content to another page and try again.");
  if (error?.message.includes("page_payload_too_large")) throw new JournalStorageLimitError("This page is too large to save. Move some content to another page and try again.");
  if (error?.message.includes("page_batch_too_large")) throw new Error("This group of pages is too large to save at once. Save fewer pages at a time.");
  if (error?.message.includes("journal_revision_conflict")) throw new JournalSyncConflictError();
  if (error && /sync_encrypted_pages_delta/.test(error.message)) throw new Error("Apply supabase/migrations/011_delta_page_sync.sql before syncing pages.");
  if (error) throw new Error(/sync_encrypted_pages|load_encrypted_journal_snapshot/.test(error.message) ? "Apply supabase/migrations/004_versioned_page_sync.sql before syncing pages." : error.message);
}

function pageUuid(id: string | number) {
  return typeof id === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id) ? id : crypto.randomUUID();
}

export async function loadEncryptedPages(masterKey: CryptoKey, journalId: string) {
  const journalKey = await getEncryptedJournalKey(masterKey, journalId);
  const { data, error } = await createClient().rpc("load_encrypted_journal_snapshot", { p_journal_id: journalId });
  fail(error);
  if (!data || !validRevision(data.revision) || !Array.isArray(data.pages)) throw new Error("The journal snapshot could not be loaded safely.");
  const rows = data.pages as PageRow[];

  const pages: PageData[] = [];
  for (const row of rows) {
    const payload = await decryptJson<PersistedPage>(row.encrypted_payload, journalKey);
    const photos = (payload.photos ?? []).map(photo => ({
      ...photo,
      src: "",
      loadError: photo.assetId ? undefined : "This photo has no encrypted asset reference.",
    }));
    pages.push({ ...payload, id: row.id, photos, drawingData: payload.drawingData || "" } satisfies PageData);
  }
  return { pages, revision: data.revision as number, updatedAt: rows.reduce((latest, row) => row.updated_at > latest ? row.updated_at : latest, "") };
}

/** Opens only one page's media. Call this for the visible page(s), not the whole journal. */
export async function loadEncryptedPageMedia(masterKey: CryptoKey, journalId: string, page: PageData) {
  const journalKey = await getEncryptedJournalKey(masterKey, journalId);
  const photos = [] as PageData["photos"];
  for (const photo of page.photos ?? []) {
    if (photo.src || !photo.assetId) { photos.push(photo); continue; }
    try {
      photos.push({ ...photo, src: await loadEncryptedAsset(photo.assetId, journalKey), loadError: undefined });
    } catch (error) {
      photos.push({ ...photo, src: "", loadError: error instanceof Error ? error.message : "This photo could not be opened." });
    }
  }
  let drawingData = page.drawingData;
  if (!drawingData && page.drawingAssetId) {
    try { drawingData = await loadEncryptedAsset(page.drawingAssetId, journalKey); } catch { /* Keep the rest of the page usable. */ }
  }
  return { ...page, photos, drawingData } satisfies PageData;
}

export async function reloadEncryptedAsset(masterKey: CryptoKey, journalId: string, assetId: string) {
  return loadEncryptedAsset(assetId, await getEncryptedJournalKey(masterKey, journalId));
}

export async function repairEncryptedPhotos(masterKey: CryptoKey, journalId: string, photos: PageData["photos"]) {
  const journalKey = await getEncryptedJournalKey(masterKey, journalId);
  const repaired = [] as PageData["photos"];
  for (const photo of photos) {
    if (!photo.assetId || (photo.src && !photo.loadError)) { repaired.push(photo); continue; }
    try {
      repaired.push({ ...photo, src: await loadEncryptedAsset(photo.assetId, journalKey), loadError: undefined });
    } catch (error) {
      repaired.push({ ...photo, src: "", loadError: error instanceof Error ? error.message : "This photo could not be reopened." });
    }
  }
  return repaired;
}

export async function syncEncryptedPages(options: {
  userId: string;
  journalId: string;
  masterKey: CryptoKey;
  pages: PageData[];
  expectedRevision: number;
  onAssetProgress?: (completed: number, total: number) => void;
}) {
  const { userId, journalId, masterKey } = options;
  if (!validRevision(options.expectedRevision)) throw new JournalSyncConflictError();
  const journalKey = await getEncryptedJournalKey(masterKey, journalId);
  const totalAssets = options.pages.reduce((total, page) => total + page.photos.filter(photo => !photo.assetId).length, 0);
  let completedAssets = 0;
  const progressed = () => options.onAssetProgress?.(++completedAssets, totalAssets);
  if (totalAssets > 0) options.onAssetProgress?.(0, totalAssets);

  // New photos upload a few at a time instead of one after another.
  const pendingPhotos = options.pages.flatMap(page => (page.photos ?? []).filter(photo => !photo.assetId));
  const uploadedIds = await mapWithConcurrency(pendingPhotos, UPLOAD_CONCURRENCY, photo =>
    uploadEncryptedAsset({ userId, journalId, journalKey, source: photo.src, name: `photo-${photo.id}` }).then(id => { progressed(); return id; }));
  const uploaded = new Map(pendingPhotos.map((photo, index) => [photo, uploadedIds[index]] as const));

  const known = savedState.get(journalId);
  const baseline = known && known.revision === options.expectedRevision ? known.fingerprints : undefined;
  const prepared = await mapWithConcurrency(options.pages, PAGE_CONCURRENCY, async (original, position) => {
    const id = pageUuid(original.id).toLowerCase();
    const photos = (original.photos ?? []).map(photo => {
      const assetId = photo.assetId ?? uploaded.get(photo);
      if (!assetId) throw new Error("The encrypted photo upload did not return an asset ID.");
      return { ...photo, assetId };
    });
    // A fresh drawing replaces the encrypted value in this page's existing row.
    // Legacy immutable asset references remain readable until the user edits.
    const inlineDrawing = !original.drawingAssetId && original.drawingData ? await prepareInlineDrawing(original.drawingData) : undefined;
    const drawingAssetId = inlineDrawing ? undefined : original.drawingAssetId;
    const runtimePage: PageData = { ...original, id, photos, drawingAssetId, drawingData: inlineDrawing ?? original.drawingData };
    const payload: PersistedPage = {
      pageName: runtimePage.pageName,
      pageDate: runtimePage.pageDate,
      title: runtimePage.title,
      note: runtimePage.note,
      placed: runtimePage.placed,
      photos: runtimePage.photos.map(photo => ({ id: photo.id, assetId: photo.assetId, x: photo.x, y: photo.y, rotation: photo.rotation, framed: photo.framed, z: photo.z, size: photo.size, shape: photo.shape, locked: photo.locked })),
      drawingAssetId: runtimePage.drawingAssetId,
      drawingData: inlineDrawing,
      joys: runtimePage.joys,
      joysVisible: runtimePage.joysVisible,
      joyLocked: runtimePage.joyLocked,
      joyPosition: runtimePage.joyPosition,
      joyTitle: runtimePage.joyTitle,
      joyColor: runtimePage.joyColor,
      joyTextColor: runtimePage.joyTextColor,
      template: runtimePage.template,
      templateTitle: runtimePage.templateTitle,
      templateBackground: runtimePage.templateBackground,
      templateLocked: runtimePage.templateLocked,
      templateBorderColor: runtimePage.templateBorderColor,
      trackerChecks: runtimePage.trackerChecks,
      todoItems: runtimePage.todoItems,
      moodEntries: runtimePage.moodEntries,
      weeklyNotes: runtimePage.weeklyNotes,
      visionGoals: runtimePage.visionGoals,
      templateLayout: runtimePage.templateLayout,
      freeTexts: runtimePage.freeTexts,
      pattern: runtimePage.pattern,
      ...(runtimePage.hideBorders ? { hideBorders: true } : {}),
      paperColor: runtimePage.paperColor,
      font: runtimePage.font,
      fontSize: runtimePage.fontSize,
      textColor: runtimePage.textColor,
    };
    const fingerprint = JSON.stringify(payload);
    const unchanged = baseline?.get(id) === fingerprint;
    const encrypted_payload = unchanged ? undefined : await encryptJson(payload, journalKey);
    return { runtimePage, fingerprint, record: { id, position, encrypted_payload } };
  });
  const runtimePages = prepared.map(item => item.runtimePage);

  const rpc = createClient().rpc.bind(createClient());
  let data: unknown, error: { message: string } | null;
  if (baseline) {
    const changed = prepared.filter(item => item.record.encrypted_payload).map(item => ({ id: item.record.id, encrypted_payload: item.record.encrypted_payload }));
    ({ data, error } = await rpc("sync_encrypted_pages_delta", {
      p_journal_id: journalId, p_changed: changed, p_order: prepared.map(item => item.record.id), p_expected_revision: options.expectedRevision,
    }));
  } else {
    const records = prepared.map(item => ({ id: item.record.id, position: item.record.position, encrypted_payload: item.record.encrypted_payload }));
    ({ data, error } = await rpc("sync_encrypted_pages", { p_journal_id: journalId, p_pages: records, p_expected_revision: options.expectedRevision }));
  }
  if (error && baseline && /sync_encrypted_pages_delta/.test(error.message) && /does not exist|schema cache|not find/i.test(error.message)) {
    // Migration 010 is not applied yet: forget the baseline so the next save uses the full RPC.
    savedState.delete(journalId);
  }
  if (error) savedState.delete(journalId);
  fail(error);
  if (!validRevision(data) || data !== options.expectedRevision + 1) { savedState.delete(journalId); throw new Error("The saved journal revision could not be verified. Reopen the journal before retrying."); }
  savedState.set(journalId, { revision: data, fingerprints: new Map(prepared.map(item => [item.record.id, item.fingerprint] as const)) });
  return { pages: runtimePages, revision: data };
}
