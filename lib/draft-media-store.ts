import { decryptJson, encryptJson, type EncryptedValue } from "@/lib/crypto";
import type { JournalDocument } from "@/lib/journal-model";

/**
 * Keeps the bulky data URLs of offline drafts (photos not uploaded yet, drawings)
 * out of localStorage, which is capped near 5 MB. The draft envelope in localStorage
 * keeps its synchronous compare-and-set behaviour but only holds small references;
 * the media itself is stored encrypted in IndexedDB. Without IndexedDB (or if it
 * fails) callers keep the media inline, exactly as before.
 */
const DB_NAME = "pin-paper-draft-media";
const MIN_BYTES = 20_000;
const REF_PREFIX = "draft-media:";
const GRACE_MS = 10 * 60_000;

type BlobRecord = { key: string; journalId: string; at: number; value: EncryptedValue };
type RefsRecord = { slot: string; keys: string[] };

function openDb(): Promise<IDBDatabase | null> {
  if (typeof indexedDB === "undefined") return Promise.resolve(null);
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, 1);
    request.onupgradeneeded = () => {
      request.result.createObjectStore("blobs", { keyPath: "key" });
      request.result.createObjectStore("refs", { keyPath: "slot" });
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

function wait<T>(request: IDBRequest<T>) {
  return new Promise<T>((resolve, reject) => { request.onsuccess = () => resolve(request.result); request.onerror = () => reject(request.error); });
}
function done(tx: IDBTransaction) {
  return new Promise<void>((resolve, reject) => { tx.oncomplete = () => resolve(); tx.onerror = () => reject(tx.error); tx.onabort = () => reject(tx.error); });
}

async function sha256(text: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, "0")).join("");
}

const isBig = (value: unknown): value is string => typeof value === "string" && value.startsWith("data:") && value.length >= MIN_BYTES;

/** Replaces big data URLs by references and stores them. Returns the original document if nothing can be moved. */
export async function externalizeDraftMedia(journalId: string, document: JournalDocument, key: CryptoKey): Promise<{ document: JournalDocument; refs: string[] }> {
  const found = new Map<string, string>();
  const refFor = async (value: string) => {
    const ref = `${journalId}:${await sha256(value)}`;
    found.set(ref, value);
    return REF_PREFIX + ref;
  };
  const pages = [];
  for (const page of document.pages) {
    const photos = [];
    for (const photo of page.photos ?? []) photos.push(isBig(photo.src) ? { ...photo, src: await refFor(photo.src) } : photo);
    pages.push({ ...page, photos, drawingData: isBig(page.drawingData) ? await refFor(page.drawingData) : page.drawingData });
  }
  if (!found.size) return { document, refs: [] };
  const db = await openDb();
  if (!db) return { document, refs: [] };
  try {
    const stored = new Set<string>();
    for (const ref of found.keys()) {
      const tx = db.transaction("blobs", "readonly");
      if (await wait(tx.objectStore("blobs").getKey(ref)) !== undefined) stored.add(ref);
    }
    const encrypted = await Promise.all([...found].filter(([ref]) => !stored.has(ref)).map(async ([ref, value]) => ({ ref, value: await encryptJson(value, key) })));
    const tx = db.transaction("blobs", "readwrite");
    for (const { ref, value } of encrypted) tx.objectStore("blobs").put({ key: ref, journalId, at: Date.now(), value } satisfies BlobRecord);
    await done(tx);
    return { document: { ...document, pages }, refs: [...found.keys()] };
  } catch {
    return { document, refs: [] };
  } finally { db.close(); }
}

/** Call after the localStorage envelope was written: records which blobs this slot uses and drops unused ones. */
export async function commitDraftMediaRefs(journalId: string, slotKey: string, refs: string[]) {
  try {
    const db = await openDb();
    if (!db) return;
    try {
      const tx = db.transaction(["blobs", "refs"], "readwrite");
      const refStore = tx.objectStore("refs");
      if (refs.length) refStore.put({ slot: slotKey, keys: refs } satisfies RefsRecord); else refStore.delete(slotKey);
      const all = await wait(refStore.getAll() as IDBRequest<RefsRecord[]>);
      const used = new Set(all.filter(row => row.slot !== slotKey).flatMap(row => row.keys));
      refs.forEach(ref => used.add(ref));
      const blobs = await wait(tx.objectStore("blobs").getAll() as IDBRequest<BlobRecord[]>);
      for (const blob of blobs) {
        // Fresh blobs may belong to another tab that has not committed yet.
        if (blob.journalId === journalId && !used.has(blob.key) && Date.now() - blob.at > GRACE_MS) tx.objectStore("blobs").delete(blob.key);
      }
      await done(tx);
    } finally { db.close(); }
  } catch { /* Cleanup is best effort; leftovers are removed by a later write. */ }
}

export async function hydrateDraftMedia(journalId: string, document: JournalDocument, key: CryptoKey): Promise<JournalDocument> {
  const isRef = (value: unknown): value is string => typeof value === "string" && value.startsWith(REF_PREFIX);
  const needed = new Set<string>();
  for (const page of document.pages) {
    for (const photo of page.photos ?? []) if (isRef(photo.src)) needed.add(photo.src.slice(REF_PREFIX.length));
    if (isRef(page.drawingData)) needed.add(page.drawingData.slice(REF_PREFIX.length));
  }
  if (!needed.size) return document;
  const values = new Map<string, string>();
  try {
    const db = await openDb();
    if (db) {
      try {
        for (const ref of needed) {
          if (!ref.startsWith(`${journalId}:`)) continue;
          const record = await wait(db.transaction("blobs", "readonly").objectStore("blobs").get(ref) as IDBRequest<BlobRecord | undefined>);
          if (record) values.set(ref, await decryptJson<string>(record.value, key));
        }
      } finally { db.close(); }
    }
  } catch { /* Missing media is reported per item below. */ }
  const lookup = (value: string) => values.get(value.slice(REF_PREFIX.length));
  return {
    ...document,
    pages: document.pages.map(page => ({
      ...page,
      photos: (page.photos ?? []).map(photo => !isRef(photo.src) ? photo : { ...photo, src: lookup(photo.src) ?? "", loadError: lookup(photo.src) ? photo.loadError : "This unsaved photo could not be restored from the offline draft." }),
      drawingData: isRef(page.drawingData) ? lookup(page.drawingData) ?? "" : page.drawingData,
    })),
  };
}
