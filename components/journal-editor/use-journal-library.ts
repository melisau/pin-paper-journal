"use client";

import { showUserText } from "@/lib/default-content";
import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import type { Book, JournalCover } from "@/lib/journal-model";
import {
  createEncryptedJournal,
  deleteEncryptedJournal,
  JournalDeletionCleanupError,
  listEncryptedJournals,
  listPendingAssetDeletions,
  retryPendingAssetDeletion,
  type PendingAssetDeletion,
  updateEncryptedJournal,
} from "@/lib/journal-repository";
import {
  clearPersistedAccountMasterKey,
  getAccountMasterKey,
  hasAccountMasterKey,
  restoreAccountMasterKey,
} from "@/lib/key-vault";
import { createClient } from "@/lib/supabase/client";
import { hasPendingCloudDraft, migrateLegacyCloudDrafts } from "@/lib/cloud-drafts";
import { decryptBackup, encryptBackup, isEncryptedBackup, makeBackup, parseBackup } from "@/lib/local-backup";
import {
  downloadMigrationBackup,
  getLocalMigrationSources,
  migrateLocalJournals,
  removeMigratedLocalCopies,
  type MigrationSource,
} from "@/lib/local-migration";
import { gcLocalMedia, resolveLocalJournalText } from "@/lib/local-media-store";
import { downloadBackupFile, importCloudBackup, makeCloudBackup } from "@/lib/cloud-backup";
import { getEncryptedStorageUsage, type StorageUsage } from "@/lib/storage-usage";
import { loadJournalStats, type JournalStat } from "@/lib/journal-stats";
import { BOOKS_STORAGE_KEY, DEFAULT_BOOKS, storageKey } from "@/components/journal-editor/editor-defaults";

type Translate = (source: string, values?: Record<string, string | number>) => string;

type Options = {
  cloudUserId?: string;
  t: Translate;
  openBook: (id: string) => void | Promise<void>;
  /** Errors in local (browser-only) mode are shown in the editor's notice. */
  setSaveError: (message: string) => void;
  /** Resolves once queued cloud saves have finished. */
  waitForSync: () => Promise<void>;
};

/** The journal shelf: loading, creating, renaming, deleting, backups, migration and sign-out. */
async function resolvedLocalJournals(books: Book[]) {
  const texts = new Map<string, string | null>();
  for (const book of books) texts.set(book.id, await resolveLocalJournalText(localStorage.getItem(storageKey(book.id))));
  return (id: string) => texts.get(id) ?? null;
}

export function useJournalLibrary({ cloudUserId, t, openBook, setSaveError, waitForSync }: Options) {
  const router = useRouter();
  const isCloud = Boolean(cloudUserId);
  const [books, setBooks] = useState<Book[]>(isCloud ? [] : DEFAULT_BOOKS),
    [libraryBusy, setLibraryBusy] = useState(isCloud),
    [libraryMessage, setLibraryMessage] = useState(""),
    [migrationSources, setMigrationSources] = useState<MigrationSource[]>([]),
    [migrationBusy, setMigrationBusy] = useState(false),
    [migratedLocalIds, setMigratedLocalIds] = useState<string[]>([]);
  const [storageUsage, setStorageUsage] = useState<StorageUsage | null>(null);
  const [journalStats, setJournalStats] = useState<Record<string, JournalStat>>({});
  const [loadError, setLoadError] = useState(""),
    [loadAttempt, setLoadAttempt] = useState(0);
  const [pendingAssetDeletions, setPendingAssetDeletions] = useState<PendingAssetDeletion[]>([]),
    [retryingDeletion, setRetryingDeletion] = useState<string | null>(null);

  useEffect(() => {
    if (isCloud) return;
    let cancelled = false;
    try {
      const raw = localStorage.getItem(BOOKS_STORAGE_KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (Array.isArray(parsed) && parsed.length)
          queueMicrotask(() => {
            if (!cancelled) setBooks(parsed);
          });
      }
    } catch {
      /* Keep the built-in shelf if old data is malformed. */
    }
    return () => {
      cancelled = true;
    };
  }, [isCloud]);

  useEffect(() => {
    if (!isCloud || !cloudUserId) return;
    let cancelled = false;
    const load = async () => {
      setLibraryBusy(true);
      setLoadError("");
      try {
        const unlocked = hasAccountMasterKey() || (await restoreAccountMasterKey(cloudUserId));
        if (cancelled) return;
        if (!unlocked) {
          router.replace("/?auth=key");
          return;
        }
        const partialBooks: Array<Book | undefined> = [];
        const loaded = await listEncryptedJournals(getAccountMasterKey(), (book, index) => {
          partialBooks[index] = book;
          if (!cancelled) setBooks(partialBooks.filter((item): item is Book => Boolean(item)));
        });
        if (!cancelled) {
          setBooks(loaded);
          setMigrationSources(await getLocalMigrationSources());
          setLibraryMessage(
            loaded.length ? "Your encrypted journals are synced." : "Create your first encrypted journal.",
          );
          void migrateLegacyCloudDrafts(
            loaded.map((book) => book.id),
            getAccountMasterKey(),
          ).then((failed) => {
            if (!cancelled && failed.length)
              setLibraryMessage(
                "Some older offline drafts could not be encrypted. Keep this browser open and try again.",
              );
          });
        }
        void loadJournalStats()
          .then((stats) => {
            if (!cancelled) setJournalStats(stats);
          })
          .catch(() => {
            /* Cards simply omit the page count and date. */
          });
        void getEncryptedStorageUsage()
          .then((usage) => {
            if (!cancelled) setStorageUsage(usage);
          })
          .catch(() => {
            if (!cancelled) setStorageUsage(null);
          });
        void listPendingAssetDeletions()
          .then((jobs) => {
            if (!cancelled) setPendingAssetDeletions(jobs);
          })
          .catch(() => {
            if (!cancelled) setPendingAssetDeletions([]);
          });
      } catch (error) {
        if (!cancelled) setLoadError(error instanceof Error ? error.message : "Your encrypted journals could not be loaded.");
      } finally {
        if (!cancelled) setLibraryBusy(false);
      }
    };
    void load();
    return () => {
      cancelled = true;
    };
  }, [isCloud, cloudUserId, router, loadAttempt]);

  const refreshStorageUsage = () => {
    void getEncryptedStorageUsage()
      .then(setStorageUsage)
      .catch(() => undefined);
  };

  const storeBooks = (next: Book[]) => {
    localStorage.setItem(BOOKS_STORAGE_KEY, JSON.stringify(next));
    setBooks(next);
  };

  const createBook = async (options: { title: string; tone: string; cover?: Book["cover"] }) => {
    const metadata: Omit<Book, "id"> = { title: options.title, tone: options.tone, label: "new memories", ...(options.cover ? { cover: options.cover } : {}) };
    if (isCloud && cloudUserId) {
      setLibraryBusy(true);
      try {
        const book = await createEncryptedJournal(cloudUserId, getAccountMasterKey(), metadata);
        setBooks((current) => [...current, book]);
        setLibraryMessage("Encrypted journal created.");
      } catch (error) {
        setLibraryMessage(error instanceof Error ? error.message : "The encrypted journal could not be created.");
      } finally {
        setLibraryBusy(false);
      }
      return;
    }
    const id = "book-" + crypto.randomUUID(),
      next = [...books, { id, ...metadata }];
    try {
      storeBooks(next);
    } catch {
      setSaveError("The new journal could not be saved because browser storage is unavailable.");
    }
  };

  const updateBookMetadata = async (id: string, changes: Partial<Omit<Book, "id">>, successMessage: string) => {
    const book = books.find((item) => item.id === id);
    if (isCloud && book) {
      setLibraryBusy(true);
      try {
        await updateEncryptedJournal(getAccountMasterKey(), book, changes);
        setBooks((current) => current.map((item) => (item.id === id ? { ...item, ...changes } : item)));
        setLibraryMessage(successMessage);
      } catch (error) {
        setLibraryMessage(error instanceof Error ? error.message : "The encrypted journal could not be updated.");
      } finally {
        setLibraryBusy(false);
      }
      return;
    }
    try {
      storeBooks(books.map((item) => (item.id === id ? { ...item, ...changes } : item)));
    } catch {
      setSaveError("The journal could not be updated.");
    }
  };

  const migrateLocal = async (backupPassword: string) => {
    if (!cloudUserId || !migrationSources.length) return;
    setMigrationBusy(true);
    try {
      const sourceIds = migrationSources.map((source) => source.book.id);
      await downloadMigrationBackup(migrationSources, backupPassword);
      const migrated = await migrateLocalJournals({
        userId: cloudUserId,
        masterKey: getAccountMasterKey(),
        sources: migrationSources,
      });
      setBooks((current) => [
        ...current,
        ...migrated.filter((book) => !current.some((existing) => existing.id === book.id)),
      ]);
      setMigratedLocalIds(sourceIds);
      setMigrationSources(await getLocalMigrationSources());
      setLibraryMessage(
        t("{count} local {kind} encrypted and moved. Local copies were kept.", {
          count: migrated.length,
          kind: migrated.length === 1 ? "journal" : "journals",
        }),
      );
    } catch (error) {
      setLibraryMessage(
        error instanceof Error ? error.message : "Local journals could not be migrated. Their local copies are safe.",
      );
    } finally {
      setMigrationBusy(false);
    }
  };

  const removeMigratedLocal = () => {
    if (
      !migratedLocalIds.length ||
      !window.confirm(
        t(
          "Remove the migrated local copies from this device? Your encrypted cloud journals and downloaded backup will remain.",
        ),
      )
    )
      return;
    const removed = removeMigratedLocalCopies(migratedLocalIds);
    setMigratedLocalIds([]);
    setLibraryMessage(
      t("{count} migrated local {kind} removed from this device.", {
        count: removed,
        kind: removed === 1 ? "copy" : "copies",
      }),
    );
  };

  const signOut = async () => {
    setLibraryBusy(true);
    try {
      await waitForSync();
      const masterKey = getAccountMasterKey(),
        pending = (await Promise.all(books.map((book) => hasPendingCloudDraft(book.id, masterKey)))).some(Boolean);
      if (
        pending &&
        !window.confirm(
          t("Some changes are still waiting to sync. Sign out anyway? The pending draft will stay on this device."),
        )
      )
        return;
      await createClient().auth.signOut({ scope: "local" });
      await clearPersistedAccountMasterKey();
      for (let i = localStorage.length - 1; i >= 0; i--) {
        const key = localStorage.key(i);
        if (!key?.startsWith("pin-paper-cloud-draft-v2:")) continue;
        try {
          const value = JSON.parse(localStorage.getItem(key) || "null");
          if (!value?.pendingSync) localStorage.removeItem(key);
        } catch {
          /* Keep an unreadable draft rather than risking data loss. */
        }
      }
      router.replace("/");
      router.refresh();
    } finally {
      setLibraryBusy(false);
    }
  };

  const deleteBook = async (book: Book) => {
    if (
      !window.confirm(
        t("Delete “{name}” and all of its {location} pages? This cannot be undone.", {
          name: showUserText(t, book.title),
          location: t(isCloud ? "encrypted cloud" : "locally saved"),
        }),
      )
    )
      return;
    if (isCloud) {
      setLibraryBusy(true);
      try {
        await deleteEncryptedJournal(book.id);
        localStorage.removeItem(storageKey(book.id));
        setBooks((current) => current.filter((item) => item.id !== book.id));
        setLibraryMessage("Encrypted journal deleted.");
        setPendingAssetDeletions(await listPendingAssetDeletions());
      } catch (error) {
        if (error instanceof JournalDeletionCleanupError) {
          localStorage.removeItem(storageKey(book.id));
          setBooks((current) => current.filter((item) => item.id !== book.id));
          setPendingAssetDeletions(await listPendingAssetDeletions().catch(() => pendingAssetDeletions));
          setLibraryMessage(
            "The journal was deleted. Some encrypted files still need cleanup; retry from the library.",
          );
        } else
          setLibraryMessage(error instanceof Error ? error.message : "The encrypted journal could not be deleted.");
      } finally {
        setLibraryBusy(false);
      }
      return;
    }
    try {
      localStorage.removeItem(storageKey(book.id));
      void gcLocalMedia();
      storeBooks(books.filter((item) => item.id !== book.id));
    } catch {
      setSaveError("The journal could not be deleted.");
    }
  };

  const retryAssetDeletion = async (job: PendingAssetDeletion) => {
    setRetryingDeletion(job.id);
    try {
      await retryPendingAssetDeletion(job);
      setPendingAssetDeletions(await listPendingAssetDeletions());
      setLibraryMessage("Encrypted file cleanup completed.");
      refreshStorageUsage();
    } catch (error) {
      setLibraryMessage(
        error instanceof Error ? error.message : "Encrypted files could not be cleaned up yet. Retry later.",
      );
    } finally {
      setRetryingDeletion(null);
    }
  };

  const exportBackup = async () => {
    const password = window.prompt(
      t("Choose a password for this encrypted backup (at least 10 characters). You will need it to import the file."),
    );
    if (password === null) return;
    setLibraryBusy(true);
    try {
      const plain = isCloud
        ? await makeCloudBackup(books, getAccountMasterKey())
        : makeBackup(books, await resolvedLocalJournals(books));
      downloadBackupFile(await encryptBackup(plain, password));
      setLibraryMessage("Password-encrypted backup downloaded. Keep its password safe.");
    } catch (error) {
      const message = error instanceof Error ? error.message : "The encrypted backup could not be created.";
      if (isCloud) setLibraryMessage(message);
      else setSaveError(message);
    } finally {
      setLibraryBusy(false);
    }
  };

  const importBackup = async (file: File) => {
    try {
      const raw = await file.text();
      let backup;
      if (isEncryptedBackup(raw)) {
        const password = window.prompt(t("Enter this backup file's password."));
        if (password === null) return;
        backup = await decryptBackup(raw, password);
      } else backup = parseBackup(raw);
      if (isCloud && cloudUserId) {
        if (
          !window.confirm(
            t("Import {count} journals as new encrypted cloud journals? Existing journals will not be replaced.", {
              count: backup.books.length,
            }),
          )
        )
          return;
        setLibraryBusy(true);
        setLibraryMessage("Encrypting and importing your backup…");
        try {
          const imported = await importCloudBackup({ backup, userId: cloudUserId, masterKey: getAccountMasterKey() });
          setBooks((current) => [...current, ...imported]);
          setLibraryMessage(
            t("{count} {kind} imported as encrypted cloud copies.", {
              count: imported.length,
              kind: imported.length === 1 ? "journal" : "journals",
            }),
          );
        } finally {
          setLibraryBusy(false);
        }
        return;
      }
      if (
        !window.confirm(
          t("Import {count} journals? This replaces the journals currently stored in this browser.", {
            count: backup.books.length,
          }),
        )
      )
        return;
      for (const book of books) localStorage.removeItem(storageKey(book.id));
      for (const book of backup.books) {
        const data = backup.journals[book.id];
        if (data) localStorage.setItem(storageKey(book.id), JSON.stringify(data));
      }
      storeBooks(backup.books);
      setSaveError("");
    } catch (error) {
      if (isCloud)
        setLibraryMessage(error instanceof Error ? error.message : "The cloud backup could not be imported.");
      else setSaveError(error instanceof Error ? error.message : "The backup could not be imported.");
    }
  };

  return {
    books,
    setBooks,
    refreshStorageUsage,
    /** Props for `<JournalLibrary>`. */
    libraryProps: {
      books,
      busy: libraryBusy,
      message: libraryMessage,
      storageUsage,
      journalStats,
      loadError,
      onRetryLoad: () => setLoadAttempt((attempt) => attempt + 1),
      pendingAssetDeletions,
      retryingDeletion,
      onRetryAssetDeletion: retryAssetDeletion,
      localMigrationCount: migrationSources.length,
      migrationBusy,
      migratedLocalCount: migratedLocalIds.length,
      onMigrateLocal: migrateLocal,
      onRemoveMigratedLocal: removeMigratedLocal,
      onCreate: createBook,
      onDelete: deleteBook,
      onExport: exportBackup,
      onImport: importBackup,
      onOpen: openBook,
      onRename: (id: string, newTitle: string) =>
        updateBookMetadata(id, { title: newTitle }, "Encrypted journal renamed."),
      onToneChange: (id: string, tone: string) =>
        updateBookMetadata(id, { tone, cover: undefined }, "A new cover colour was saved."),
      onCoverChange: (id: string, cover?: JournalCover) =>
        updateBookMetadata(id, { cover }, "A new journal appearance was saved."),
      onSignOut: isCloud ? signOut : undefined,
    },
  };
}
