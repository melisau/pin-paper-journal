import type { PageData } from "@/lib/journal-model";

/**
 * Signed-out (local mode) journals live in localStorage, which is capped near 5 MB.
 * Photos and drawings are the bulky part, so large data URLs are moved to IndexedDB
 * and the stored journal keeps a short `local-media:<hash>` reference instead.
 * If IndexedDB is unavailable or fails, the media simply stays inline as before.
 * Readers must call resolveLocalJournalText before parsing a stored journal.
 */
const DB_NAME = "pin-paper-local-media";
const REF_PREFIX = "local-media:";
const REF_PATTERN = /local-media:[0-9a-f]{64}/g;
const MIN_LENGTH = 20_000;
const GRACE_MS = 10 * 60_000;
const JOURNAL_KEY_PREFIX = "pin-paper-journal";

type BlobRecord = { key: string; at: number; value: string };

function openDb(): Promise<IDBDatabase | null> {
  if (typeof indexedDB === "undefined") return Promise.resolve(null);
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, 1);
    request.onupgradeneeded = () => { request.result.createObjectStore("blobs", { keyPath: "key" }); };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}
const wait = <T,>(request: IDBRequest<T>) => new Promise<T>((resolve, reject) => { request.onsuccess = () => resolve(request.result); request.onerror = () => reject(request.error); });
const done = (tx: IDBTransaction) => new Promise<void>((resolve, reject) => { tx.oncomplete = () => resolve(); tx.onerror = () => reject(tx.error); tx.onabort = () => reject(tx.error); });

async function sha256(text: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, "0")).join("");
}

const isBig = (value: unknown): value is string => typeof value === "string" && value.startsWith("data:") && value.length >= MIN_LENGTH;

/** Moves large photos and drawings into IndexedDB; returns the pages with references (or the input if that is not possible). */
export async function externalizeLocalPages(pages: PageData[]): Promise<PageData[]> {
  const found = new Map<string, string>();
  const refFor = async (value: string) => {
    const ref = REF_PREFIX + await sha256(value);
    found.set(ref, value);
    return ref;
  };
  const next: PageData[] = [];
  for (const page of pages) {
    const photos = [];
    for (const photo of page.photos ?? []) photos.push(isBig(photo.src) ? { ...photo, src: await refFor(photo.src) } : photo);
    next.push({ ...page, photos, drawingData: isBig(page.drawingData) ? await refFor(page.drawingData) : page.drawingData });
  }
  if (!found.size) return pages;
  try {
    const db = await openDb();
    if (!db) return pages;
    try {
      const tx = db.transaction("blobs", "readwrite");
      const store = tx.objectStore("blobs");
      for (const [key, value] of found) store.put({ key, at: Date.now(), value } satisfies BlobRecord);
      await done(tx);
    } finally { db.close(); }
    return next;
  } catch {
    return pages;
  }
}

/** Replaces `local-media:` references in a stored journal's JSON text by the original data URLs. */
export async function resolveLocalJournalText(raw: string | null): Promise<string | null> {
  if (!raw || !raw.includes(REF_PREFIX)) return raw;
  const refs = new Set(raw.match(REF_PATTERN) ?? []);
  if (!refs.size) return raw;
  const values = new Map<string, string>();
  try {
    const db = await openDb();
    if (db) {
      try {
        const store = db.transaction("blobs", "readonly").objectStore("blobs");
        for (const ref of refs) {
          const record = await wait(store.get(ref) as IDBRequest<BlobRecord | undefined>);
          if (record) values.set(ref, record.value);
        }
      } finally { db.close(); }
    }
  } catch { /* Missing media is shown as an empty photo rather than blocking the journal. */ }
  const fix = (value: string) => (value.startsWith(REF_PREFIX) ? values.get(value) ?? "" : value);
  try {
    const data = JSON.parse(raw) as { pages?: PageData[]; photos?: PageData["photos"]; drawingData?: string };
    const fixPage = (page: PageData): PageData => ({ ...page, photos: (page.photos ?? []).map(photo => ({ ...photo, src: fix(photo.src ?? "") })), drawingData: fix(page.drawingData ?? "") });
    if (Array.isArray(data.pages)) data.pages = data.pages.map(fixPage);
    else Object.assign(data, fixPage(data as unknown as PageData));
    return JSON.stringify(data);
  } catch {
    return raw;
  }
}

/** Deletes stored media that no local journal references any more (keeps fresh blobs for a grace period). */
export async function gcLocalMedia() {
  try {
    const used = new Set<string>();
    for (let i = 0; i < localStorage.length; i++) {
      const name = localStorage.key(i);
      if (!name?.startsWith(JOURNAL_KEY_PREFIX)) continue;
      for (const ref of localStorage.getItem(name)?.match(REF_PATTERN) ?? []) used.add(ref);
    }
    const db = await openDb();
    if (!db) return;
    try {
      const tx = db.transaction("blobs", "readwrite");
      const store = tx.objectStore("blobs");
      const all = await wait(store.getAll() as IDBRequest<BlobRecord[]>);
      for (const record of all) if (!used.has(record.key) && Date.now() - record.at > GRACE_MS) store.delete(record.key);
      await done(tx);
    } finally { db.close(); }
  } catch { /* Cleanup is best effort. */ }
}
