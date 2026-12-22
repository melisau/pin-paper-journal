"use client";
import { externalizeLocalPages, gcLocalMedia, resolveLocalJournalText } from "@/lib/local-media-store";
import { showUserText } from "@/lib/default-content";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Brush, FileText, Images, RotateCcw, Sparkles, Type, X } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { JournalLibrary } from "@/components/journal-library";
import { AppNotice } from "@/components/app-notice";
import type { CatalogSticker } from "@/components/sticker-catalog";
import { JournalTemplateLayer } from "@/components/journal-template";
import type { JournalDocument, JournalTemplate, PageData, Photo } from "@/lib/journal-model";
import { PageFinder } from "@/components/page-finder";
import { compressImage, processImageBatch, readFileAsDataUrl } from "@/lib/image-compression";
import { getAccountMasterKey } from "@/lib/key-vault";
import {
  acknowledgeRecoveredDraft,
  discardRecoveredDraft,
  markCloudDraftSynced,
  readCloudDraft,
  readTabCloudDraft,
  writeCloudDraft,
} from "@/lib/cloud-drafts";
import { JournalSyncConflictError, SYNC_CONFLICT_MESSAGE, validRevision } from "@/lib/sync-conflict";
import { copyConflictingJournal } from "@/lib/conflict-copy";
import { JournalStorageLimitError } from "@/lib/storage-errors";
import {
  loadEncryptedPageMedia,
  loadEncryptedPages,
  reloadEncryptedAsset,
  repairEncryptedPhotos,
  syncEncryptedPages,
} from "@/lib/page-repository";
import { revokeAllEncryptedAssetUrls, revokeEncryptedAssetUrl } from "@/lib/asset-repository";
import { recordOperationalEvent } from "@/lib/error-monitoring";
import { moveItem, removeItem } from "@/lib/page-order";
import { isOfflineSyncError, isServerUnreachableError, OFFLINE_DRAFT_MESSAGE, SERVER_UNREACHABLE_MESSAGE } from "@/lib/sync-errors";
import { exportJournalPage } from "@/lib/page-export";
import { coverEdgeColor } from "@/lib/cover-colors";
import { clampJournalPosition, pageScaledPixels } from "@/lib/journal-layout";
import type { TurnSide } from "@/lib/page-curl";
import {
  asLoosePhoto,
  captionInk,
  fillPageWith,
  loosePhotos,
  pageInk,
  pagePicture,
  paperClasses,
  replacePagePicture,
  type ReadyPicture,
} from "@/lib/page-picture";
import { useDebouncedEffect } from "@/lib/use-debounced-effect";
import { journalChangeSignature } from "@/lib/journal-change-signature";
import { useStableCallback } from "@/lib/use-stable-callback";
import { addVisionGoal, arrangeCollage, pinVisionGoals, CORK_PAPER, VISION_AFFIRMATIONS, VISION_TEMPLATE_LAYOUT, type CollageLayout } from "@/lib/vision-board";
import { useLanguage } from "@/components/language-switcher";
import {
  blankPage,
  DARK_PAPER,
  DEFAULT_TEMPLATE_LAYOUT,
  DEFAULT_TEMPLATE_TITLES,
  displayPageName,
  editablePageFromPage,
  editablePageFromStored,
  formatPageDate,
  hasBrokenPhoto,
  initialEditablePage,
  journalLineHeight,
  resetEditablePage,
  storageKey,
  themes,
  type EditorTheme,
  type PenType,
} from "@/components/journal-editor/editor-defaults";
import { usePageState } from "@/components/journal-editor/use-page-state";
import { usePageHistory } from "@/components/journal-editor/use-page-history";
import { useObjectDrag, type DragKind } from "@/components/journal-editor/use-object-drag";
import { useDrawingCanvas } from "@/components/journal-editor/use-drawing-canvas";
import { useJournalLibrary } from "@/components/journal-editor/use-journal-library";
import { EditorTopbar, type SaveState } from "@/components/journal-editor/editor-topbar";
import { CompanionPage } from "@/components/journal-editor/companion-page";
import { PageBinding, PageCorner } from "@/components/journal-editor/page-binding";
import { PagePicture, PagePictureTools } from "@/components/journal-editor/page-picture";
import { PageTurnLayer, type PageTurn, type TurnPointer } from "@/components/journal-editor/page-turn-layer";
import { usePageDrag } from "@/components/journal-editor/use-page-drag";
import { FreeTextLayer, JoyCard, PhotoLayer, StickerLayer } from "@/components/journal-editor/page-objects";
import {
  DrawTools,
  LockPanel,
  PaperTools,
  PhotoTools,
  StickerTools,
  WriteTools,
} from "@/components/journal-editor/tool-drawer";

const TOOLS = [
  { id: "write", icon: <Type />, n: "Write" },
  { id: "photos", icon: <Images />, n: "Photos" },
  { id: "stickers", icon: <Sparkles />, n: "Stickers" },
  { id: "draw", icon: <Brush />, n: "Draw" },
  { id: "paper", icon: <FileText />, n: "Paper" },
];

export default function Home({ cloudUserId }: { cloudUserId?: string }) {
  const { language, t } = useLanguage();
  const isCloud = Boolean(cloudUserId);
  const [screen, setScreen] = useState<"shelf" | "editor">("shelf"),
    [activeBook, setActiveBook] = useState("august"),
    [tool, setTool] = useState("write"),
    [readingMode, setReadingMode] = useState(false),
    [pagePanelOpen, setPagePanelOpen] = useState(false);
  const [turn, setTurn] = useState<PageTurn | null>(null);
  const turnPointer = useRef<TurnPointer>({ x: 0, y: 0, startY: 0, released: null, hurry: false }),
    queuedTurn = useRef<TurnSide | 0>(0),
    /** Set from the press until the turn is on screen. */
    startingTurn = useRef(false);
  const [singlePage, setSinglePage] = useState(false);
  const [theme, setTheme] = useState<EditorTheme>(themes[0]);

  // The open page. Every field has a stable `setX`; `page` is one immutable object.
  const pageState = usePageState(initialEditablePage);
  const { page, setPage, setters } = pageState;
  const { setPlaced, setPhotos, setFreeTexts, setDrawingData, setDrawingAssetId, setJoys, setJoysVisible } = setters;
  const { setPaperColor, setTextColor, setPattern, setHideBorders, setTemplate, setTemplateTitle, setTemplateLayout } = setters;
  const { setJoyPosition, setPageName, setPageDate, setTitle, setNote, setTemplateTitle: setTemplateHeading } = setters;
  const { placed, photos, freeTexts, joyLocked } = page;
  const picture = pagePicture(photos),
    laidPhotos = useMemo(() => loosePhotos(photos), [photos]);

  const [selectedSticker, setSelectedSticker] = useState<number | null>(null),
    [selectedText, setSelectedText] = useState<number | null>(null),
    [selected, setSelected] = useState<number | null>(null);
  const [saveState, setSaveState] = useState<SaveState>("idle"),
    [saveError, setSaveError] = useState(""),
    [assetProgress, setAssetProgress] = useState<{ completed: number; total: number } | null>(null);
  const [repairingPhotos, setRepairingPhotos] = useState<Set<number>>(new Set());
  const [drawing, setDrawing] = useState(false),
    [penColor, setPenColor] = useState("#5b4b43"),
    [penType, setPenType] = useState<PenType>("fine");
  const [paperScope, setPaperScope] = useState<"page" | "journal">("page");
  const [pages, setPages] = useState<PageData[]>([]),
    [pageIndex, setPageIndex] = useState(0);
  const [pageSearch, setPageSearch] = useState("");
  const pageRef = useRef<HTMLDivElement>(null),
    hydratedBook = useRef("");
  const mediaGeneration = useRef(0),
    visiblePage = useRef<{ book: string; index: number; id: string | number | undefined }>({
      book: "",
      index: 0,
      id: undefined,
    });
  const syncQueue = useRef<Promise<void>>(Promise.resolve()),
    syncRequest = useRef(0),
    pagehidePersist = useRef<() => void>(() => undefined),
    lastPersisted = useRef({ book: "", signature: "" });
  const revisions = useRef(new Map<string, number>()),
    conflictedJournals = useRef(new Set<string>()),
    recoveredDrafts = useRef(new Map<string, JournalDocument>()),
    draftSlot = useRef("");
  const [syncConflict, setSyncConflict] = useState(false),
    [copyingConflict, setCopyingConflict] = useState(false);
  const getDraftSlot = () => draftSlot.current || (draftSlot.current = crypto.randomUUID());


  const { canvasRef, startDraw, draw, finishDrawing, clearCanvas, forgetCapturedDrawing } = useDrawingCanvas({
    pageRef,
    active: screen === "editor",
    bookId: activeBook,
    pageIndex,
    drawingData: page.drawingData,
    drawing,
    penColor,
    penType,
    fontSize: page.fontSize,
    onDrawingChange: (data) => {
      setDrawingData(data);
      setDrawingAssetId(undefined);
    },
    onError: setSaveError,
  });

  useEffect(() => {
    const q = window.matchMedia("(max-width: 650px)"),
      sync = () => {
        setSinglePage(q.matches);
        if (q.matches) setTool("");
      };
    sync();
    q.addEventListener("change", sync);
    return () => q.removeEventListener("change", sync);
  }, []);
  useEffect(() => () => revokeAllEncryptedAssetUrls(), []);

  const clearSelection = () => {
    setSelected(null);
    setSelectedSticker(null);
    setSelectedText(null);
  };
  const resetBook = () => {
    setPages([]);
    setPageIndex(0);
    setPage(resetEditablePage());
    setTheme(themes[0]);
    clearSelection();
  };
  const hydrate = (raw: string | null) => {
    if (!raw) {
      resetBook();
      return;
    }
    try {
      const d = JSON.parse(raw);
      const first = d.pages?.[0] || d;
      if (!first) {
        resetBook();
        return;
      }
      setPages(d.pages || []);
      setPageIndex(0);
      setPage(editablePageFromStored(first));
      setTheme(themes.find((item) => item.name === d.theme) || themes[0]);
      clearSelection();
    } catch {
      resetBook();
    }
  };
  const loadPage = (p: PageData, i: number) => {
    forgetCapturedDrawing();
    setPageIndex(i);
    setPage(editablePageFromPage(p, i));
    clearSelection();
  };

  // The open page as a journal page. It only changes when the page does, so it can
  // feed autosave, undo history and memoized children without serializing anything.
  const currentPageId = pages[pageIndex]?.id;
  const currentPreview = useMemo<PageData>(() => ({ id: currentPageId || 0, ...page }), [currentPageId, page]);
  const snapshot = (): PageData => ({ ...currentPreview, id: currentPageId || crypto.randomUUID() });
  /** All pages, with the open page's latest edits in place. */
  const pagesWithCurrent = () =>
    pages.length ? pages.map((item, index) => (index === pageIndex ? snapshot() : item)) : [snapshot()];

  const history = usePageHistory(currentPreview, screen === "editor", (restored) => {
    setPages((existing) =>
      existing.length ? existing.map((item, index) => (index === pageIndex ? restored : item)) : [restored],
    );
    loadPage(restored, pageIndex);
  });

  const openBook = async (id: string) => {
    const generation = ++mediaGeneration.current;
    syncRequest.current++;
    hydratedBook.current = "";
    revokeAllEncryptedAssetUrls();
    history.reset();
    queuedTurn.current = 0;
    startingTurn.current = false;
    setTurn(null);
    setReadingMode(false);
    setSyncConflict(false);
    setActiveBook(id);
    setSaveState(isCloud ? "saving" : "idle");
    setSaveError("");
    setScreen("editor");
    if (!isCloud) {
      const stored = await resolveLocalJournalText(localStorage.getItem(storageKey(id)));
      if (generation !== mediaGeneration.current) return;
      hydrate(stored);
      hydratedBook.current = id;
      return;
    }
    let draft: JournalDocument | null = null;
    try {
      const tabSlot = getDraftSlot();
      draft = await readTabCloudDraft(id, getAccountMasterKey(), tabSlot);
      if (generation !== mediaGeneration.current) return;
      const loaded = await loadEncryptedPages(getAccountMasterKey(), id);
      if (generation !== mediaGeneration.current) return;
      if (draft?.pendingSync) {
        if (!validRevision(draft.baseRevision)) {
          if (journalChangeSignature(draft.pages, draft.theme) === journalChangeSignature(loaded.pages, draft.theme)) {
            await acknowledgeRecoveredDraft(id, getAccountMasterKey(), draft);
            revisions.current.set(id, loaded.revision);
            conflictedJournals.current.delete(id);
            if (loaded.pages.length) hydrate(JSON.stringify({ pages: loaded.pages, theme: draft.theme }));
            else resetBook();
            hydratedBook.current = id;
            setSaveState("saved");
            setSaveError("");
            return;
          }
          recoveredDrafts.current.set(id, draft);
          hydrate(JSON.stringify(draft));
          hydratedBook.current = id;
          revisions.current.set(id, loaded.revision);
          conflictedJournals.current.add(id);
          setSyncConflict(true);
          setSaveState("error");
          setSaveError(
            "This older offline draft has no saved version number. Your draft is safe; choose whether to keep it separately or open the current cloud version.",
          );
          return;
        }
        recoveredDrafts.current.set(id, draft);
        hydrate(JSON.stringify(draft));
        hydratedBook.current = id;
        if (validRevision(draft.baseRevision)) revisions.current.set(id, draft.baseRevision);
        else revisions.current.delete(id);
        setSaveError("Offline changes are safe on this device and waiting to sync.");
        const own = await writeCloudDraft(
          id,
          draft.pages,
          draft.theme,
          true,
          getAccountMasterKey(),
          draft.baseRevision,
          getDraftSlot(),
        );
        if (generation === mediaGeneration.current)
          void queueCloudSync(id, draft.pages, draft.theme, true, own.draftToken);
        return;
      }
      revisions.current.set(id, loaded.revision);
      conflictedJournals.current.delete(id);
      if (loaded.pages.length) hydrate(JSON.stringify({ pages: loaded.pages, theme: "Blush" }));
      else resetBook();
      hydratedBook.current = id;
      setSaveState("saved");
    } catch (error) {
      if (generation !== mediaGeneration.current) return;
      if (draft) {
        hydrate(JSON.stringify(draft));
        hydratedBook.current = id;
      }
      setSaveState("error");
      setSaveError(error instanceof Error ? error.message : "Encrypted pages could not be loaded.");
    }
  };

  const library = useJournalLibrary({
    cloudUserId,
    t,
    openBook,
    setSaveError,
    waitForSync: useStableCallback(() => syncQueue.current.catch(() => undefined)),
  });
  const { books, setBooks } = library;
  const applyPaperColor = (color: string) => {
    const dark = color === DARK_PAPER,
      ink = dark ? "#fffaf0" : page.paperColor === DARK_PAPER ? "#66564b" : page.textColor;
    setPaperColor(color);
    setTextColor(ink);
    if (paperScope === "journal")
      setPages(
        pagesWithCurrent().map((item) => ({
          ...item,
          paperColor: color,
          textColor: dark ? "#fffaf0" : item.paperColor === DARK_PAPER ? "#66564b" : item.textColor,
        })),
      );
  };
  const applyHideBorders = (hide: boolean) => {
    setHideBorders(hide);
    if (paperScope === "journal") setPages(pagesWithCurrent().map((item) => ({ ...item, hideBorders: hide })));
  };
  const applyPaperPattern = (next: string) => {
    // Parchment and cork are textured surfaces with their own base colour and a darker ink.
    const surface =
      next === "retro"
        ? { paperColor: "#d8aa73", textColor: "#4b3426" }
        : next === CORK_PAPER.pattern
          ? { paperColor: CORK_PAPER.paperColor, textColor: CORK_PAPER.textColor }
          : null;
    setPattern(next);
    if (surface) {
      setPaperColor(surface.paperColor);
      setTextColor(surface.textColor);
    }
    if (paperScope === "journal")
      setPages(
        pagesWithCurrent().map((item) => ({
          ...item,
          pattern: next,
          ...(surface ?? {}),
        })),
      );
  };
  const queueCloudSync = (
    journalId: string,
    next: PageData[],
    themeName: string,
    quiet = false,
    draftToken?: string,
  ) => {
    if (!cloudUserId) return Promise.resolve();
    const request = ++syncRequest.current;
    const generation = mediaGeneration.current;
    const isCurrent = () => request === syncRequest.current && generation === mediaGeneration.current;
    if (!quiet) setSaveState("saving");
    recordOperationalEvent("sync", "started");
    syncQueue.current = syncQueue.current
      .catch(() => undefined)
      .then(async () => {
        if (conflictedJournals.current.has(journalId)) throw new JournalSyncConflictError();
        if (!navigator.onLine) throw new TypeError("Offline");
        const expectedRevision = revisions.current.get(journalId);
        if (!validRevision(expectedRevision)) throw new JournalSyncConflictError();
        const result = await syncEncryptedPages({
          userId: cloudUserId,
          journalId,
          masterKey: getAccountMasterKey(),
          pages: next,
          expectedRevision,
          onAssetProgress: (completed, total) => {
            if (isCurrent()) setAssetProgress({ completed, total });
          },
        });
        revisions.current.set(journalId, result.revision);
        const synced = result.pages;
        await markCloudDraftSynced(
          journalId,
          synced,
          themeName,
          getAccountMasterKey(),
          result.revision,
          getDraftSlot(),
          draftToken,
        );
        const recovered = recoveredDrafts.current.get(journalId);
        if (recovered && recovered.draftSlot !== getDraftSlot()) {
          await acknowledgeRecoveredDraft(journalId, getAccountMasterKey(), recovered);
          recoveredDrafts.current.delete(journalId);
        }
        if (isCurrent()) {
          const assetIds = new Map(
            synced.flatMap((item) =>
              item.photos.filter((photo) => photo.assetId).map((photo) => [photo.id, photo.assetId] as const),
            ),
          );
          // Keep array identity when nothing changes, so autosave and history stay quiet.
          const attachAssetIds = (items: Photo[]) =>
            items.some((photo) => assetIds.has(photo.id) && photo.assetId !== assetIds.get(photo.id))
              ? items.map((photo) => (assetIds.has(photo.id) ? { ...photo, assetId: assetIds.get(photo.id) } : photo))
              : items;
          setPhotos(attachAssetIds);
          setPages((existing) => existing.map((item) => ({ ...item, photos: attachAssetIds(item.photos) })));
          setAssetProgress(null);
          setSaveState("saved");
          setSaveError("");
          recordOperationalEvent("sync", "success");
          library.refreshStorageUsage();
        }
      })
      .catch((error) => {
        if (error instanceof JournalSyncConflictError) conflictedJournals.current.add(journalId);
        if (isCurrent()) {
          setAssetProgress(null);
          if (error instanceof JournalSyncConflictError) {
            setSyncConflict(true);
            setSaveState("error");
            setSaveError(SYNC_CONFLICT_MESSAGE);
            recordOperationalEvent("sync", "failure", error);
          } else if (error instanceof JournalStorageLimitError) {
            setSaveState("error");
            setSaveError(error.message);
            recordOperationalEvent("sync", "failure", error);
          } else if (isOfflineSyncError(error)) {
            setSaveState("offline");
            setSaveError(OFFLINE_DRAFT_MESSAGE);
            recordOperationalEvent("sync", "offline", error);
          } else if (isServerUnreachableError(error)) {
            setSaveState("error");
            setSaveError(SERVER_UNREACHABLE_MESSAGE);
            recordOperationalEvent("sync", "failure", error);
          } else {
            setSaveState("error");
            setSaveError("Cloud sync could not finish. Your local draft is safe.");
            recordOperationalEvent("sync", "failure", error);
          }
        }
      });
    return syncQueue.current;
  };
  const persistPages = async (next: PageData[], manual = false) => {
    try {
      if (isCloud) {
        const draft = await writeCloudDraft(
          activeBook,
          next,
          theme.name,
          true,
          getAccountMasterKey(),
          revisions.current.get(activeBook),
          getDraftSlot(),
        );
        lastPersisted.current = { book: activeBook, signature: journalChangeSignature(next, theme.name) };
        if (conflictedJournals.current.has(activeBook)) {
          setSyncConflict(true);
          setSaveState("error");
          setSaveError(SYNC_CONFLICT_MESSAGE);
        } else void queueCloudSync(activeBook, next, theme.name, !manual, draft.draftToken);
      } else {
        const stored = await externalizeLocalPages(next);
        localStorage.setItem(
          storageKey(activeBook),
          JSON.stringify({ version: 1, pages: stored, theme: theme.name, updatedAt: new Date().toISOString() }),
        );
        void gcLocalMedia();
        lastPersisted.current = { book: activeBook, signature: journalChangeSignature(next, theme.name) };
        if (manual) setSaveState("saved");
      }
      return true;
    } catch (error) {
      setSaveState("error");
      setSaveError(
        error instanceof DOMException && error.name === "QuotaExceededError"
          ? "Browser storage is full. Remove some photos or export this page before leaving."
          : "This journal could not be saved securely. Please keep this tab open and try again.",
      );
      return false;
    }
  };
  const save = async () => {
    setSaveState("saving");
    const next = pagesWithCurrent();
    setPages(next);
    setDrawingData(next[pageIndex].drawingData);
    return await persistPages(next, true);
  };
  useEffect(() => {
    if (screen !== "editor") return;
    const persist = () => pagehidePersist.current();
    window.addEventListener("pagehide", persist);
    return () => window.removeEventListener("pagehide", persist);
  }, [screen, activeBook]);
  useEffect(() => {
    if (!isCloud) return;
    const retry = () => {
      if (conflictedJournals.current.has(activeBook)) return;
      void readCloudDraft(activeBook, getAccountMasterKey(), getDraftSlot())
        .then((draft) => {
          if (screen === "editor" && draft?.pendingSync)
            void queueCloudSync(activeBook, draft.pages, draft.theme, true, draft.draftToken);
        })
        .catch(() => undefined);
    };
    window.addEventListener("online", retry);
    return () => window.removeEventListener("online", retry);
    // eslint-disable-next-line react-hooks/exhaustive-deps -- re-subscribe only when the open journal changes.
  }, [isCloud, activeBook, screen]);

  const goPage = (i: number) => {
    if (i === pageIndex || i < 0 || i >= Math.max(1, pages.length)) return;
    const direction: TurnSide = i > pageIndex ? 1 : -1;
    if (turn || startingTurn.current) {
      // A second press during a turn finishes it quickly and then turns once more.
      if (!turn || (!turn.held && turn.direction === direction)) {
        turnPointer.current.hurry = true;
        queuedTurn.current = direction;
      }
      return;
    }
    const next = pagesWithCurrent();
    const sameSpread = !singlePage && Math.floor(i / 2) === Math.floor(pageIndex / 2);
    if (sameSpread || window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) {
      setPages(next);
      loadPage(next[i], i);
      return;
    }
    turnPointer.current.hurry = false;
    startingTurn.current = true;
    // Preparing the pictures of the pages takes a moment on a slow phone: let the press show first.
    requestAnimationFrame(() =>
      window.setTimeout(() => {
        // Another journal was opened in between.
        if (!startingTurn.current) return;
        setPages(next);
        setTurn({ direction, target: i, grip: 1, held: false, from: pageIndex, pages: next });
      }),
    );
  };
  /** The turned page has landed: open it for editing, or leave everything as it was. */
  const finishTurn = useStableCallback((completed: boolean) => {
    if (!turn) return;
    if (completed) {
      const next = pagesWithCurrent();
      if (next[turn.target]) {
        setPages(next);
        loadPage(next[turn.target], turn.target);
      }
    }
    // The pictures of the pages stay for two frames, until the live page has painted below them.
    requestAnimationFrame(() => requestAnimationFrame(() => setTurn((current) => (current === turn ? null : current))));
  });
  const selectPage = (i: number) => {
    if (turn || i === pageIndex || !pages[i]) return;
    const next = pages.map((item, n) => (n === pageIndex ? snapshot() : item));
    setPages(next);
    loadPage(next[i], i);
  };
  const addPage = () => {
    if (turn) return;
    const current = pagesWithCurrent();
    const blank = blankPage(current.length + 1, page);
    const next = [...current, blank];
    setPages(next);
    loadPage(blank, next.length - 1);
  };
  const deletePage = () => {
    if (
      turn ||
      !window.confirm(
        t("Delete “{name}”? This cannot be undone.", {
          name: displayPageName(page.pageName, t) || `${t("Page")} ${pageIndex + 1}`,
        }),
      )
    )
      return;
    const current = pagesWithCurrent();
    if (current.length === 1) {
      resetBook();
      history.clear();
      return;
    }
    const next = removeItem(current, pageIndex),
      nextIndex = Math.min(pageIndex, next.length - 1);
    setPages(next);
    loadPage(next[nextIndex], nextIndex);
  };
  const movePage = (direction: -1 | 1) => {
    const target = pageIndex + direction;
    if (turn || target < 0 || target >= Math.max(1, pages.length)) return;
    const next = moveItem(pagesWithCurrent(), pageIndex, target);
    setPages(next);
    loadPage(next[target], target);
  };
  const sharePage = async () => {
    try {
      await exportJournalPage(snapshot(), page.title);
      setSaveError("");
    } catch (error) {
      setSaveError(
        error instanceof Error
          ? t("Page export failed: {detail}", { detail: error.message })
          : "The page could not be exported.",
      );
    }
  };
  const saveConflictCopy = async () => {
    if (!cloudUserId || copyingConflict) return;
    const book = books.find((item) => item.id === activeBook);
    if (!book) return;
    setCopyingConflict(true);
    try {
      const next = pagesWithCurrent();
      const draft = await writeCloudDraft(
        book.id,
        next,
        theme.name,
        true,
        getAccountMasterKey(),
        revisions.current.get(book.id),
        getDraftSlot(),
      );
      const copied = await copyConflictingJournal({
        userId: cloudUserId,
        masterKey: getAccountMasterKey(),
        book,
        pages: next,
        title: `${book.title} (${t("Separate copy")})`,
      });
      setBooks((current) => [...current, copied]);
      await acknowledgeRecoveredDraft(book.id, getAccountMasterKey(), { ...draft, draftSlot: getDraftSlot() });
      const recovered = recoveredDrafts.current.get(book.id);
      if (recovered) {
        await acknowledgeRecoveredDraft(book.id, getAccountMasterKey(), recovered);
        recoveredDrafts.current.delete(book.id);
      }
      await openBook(copied.id);
    } catch (error) {
      setSaveError(
        error instanceof Error ? error.message : "The separate copy could not be saved. Your draft is still safe.",
      );
    } finally {
      setCopyingConflict(false);
    }
  };
  const discardConflictDraft = async () => {
    const id = activeBook;
    if (!cloudUserId || copyingConflict) return;
    setCopyingConflict(true);
    try {
      const key = getAccountMasterKey(),
        slot = getDraftSlot(),
        recovered = recoveredDrafts.current.get(id);
      if (recovered) await discardRecoveredDraft(id, key, recovered, slot);
      const own = await readCloudDraft(id, key, slot);
      if (own?.pendingSync) await acknowledgeRecoveredDraft(id, key, own);
      const latest = await loadEncryptedPages(key, id);
      revisions.current.set(id, latest.revision);
      conflictedJournals.current.delete(id);
      recoveredDrafts.current.delete(id);
      setSyncConflict(false);
      setSaveError("");
      if (latest.pages.length) hydrate(JSON.stringify({ pages: latest.pages, theme: theme.name }));
      else resetBook();
      hydratedBook.current = id;
      setSaveState("saved");
    } catch (error) {
      setSaveError(
        error instanceof Error
          ? error.message
          : "The cloud version could not be opened. Your local draft is still on this device.",
      );
    } finally {
      setCopyingConflict(false);
    }
  };

  const addSticker = useStableCallback((item: CatalogSticker, position?: { x: number; y: number }) => {
    const id = Date.now();
    setPlaced((items) => [
      ...items,
      {
        id,
        value: item.value,
        category: item.category,
        kind: item.kind || "sticker",
        x: position?.x ?? 18 + Math.random() * 58,
        y: position?.y ?? 16 + Math.random() * 60,
        rotation: item.kind === "tape" ? -2 : -10 + Math.random() * 20,
        size: item.kind === "tape" ? 190 : 52,
        z: Math.max(0, ...items.map((entry) => entry.z || 0)) + 1,
        opacity: item.kind === "tape" ? 0.82 : 1,
      },
    ]);
    setSelectedSticker(id);
    setSelected(null);
    setSelectedText(null);
  });
  const addFreeText = useStableCallback(() => {
    setDrawing(false);
    const id = Date.now();
    setFreeTexts((items) => [
      ...items,
      {
        id,
        text: "Write anywhere…",
        x: 28,
        y: 42,
        rotation: 0,
        size: 18,
        z: Math.max(0, ...items.map((item) => item.z)) + 1,
      },
    ]);
    setSelectedText(id);
    setSelectedSticker(null);
    setSelected(null);
  });
  const dropCatalogSticker = (event: React.DragEvent<HTMLDivElement>) => {
    event.preventDefault();
    const raw = event.dataTransfer.getData("application/x-journal-sticker");
    if (!raw) return;
    try {
      const item = JSON.parse(raw) as CatalogSticker,
        bounds = event.currentTarget.getBoundingClientRect();
      addSticker(item, {
        x: clampJournalPosition(((event.clientX - bounds.left) / bounds.width) * 100, 15),
        y: clampJournalPosition(((event.clientY - bounds.top) / bounds.height) * 100, 10),
      });
    } catch {
      /* Ignore malformed external drag data. */
    }
  };
  const upload = useStableCallback(async (files: FileList | null) => {
    await processImageBatch(Array.from(files || []), async (file, i) => {
      try {
        const compressed = await compressImage(file),
          src = await readFileAsDataUrl(compressed),
          id = Date.now() + i;
        setPhotos((p) => [
          ...p,
          {
            id,
            src,
            x: 20 + i * 5,
            y: 22 + i * 5,
            rotation: -4 + i * 3,
            framed: true,
            z: Math.max(0, ...p.map((x) => x.z)) + 1,
            size: 180,
            shape: "square",
          },
        ]);
        setSelected(id);
        setSaveError("");
      } catch (error) {
        setSaveError(error instanceof Error ? error.message : t("{name} could not be added.", { name: file.name }));
      }
    });
  });

  /** Puts a picture under the whole page. The page's writing stays saved underneath. */
  const fillPage = async (name: string, prepare: () => Promise<File>, ink?: string) => {
    const opened = visiblePage.current.id;
    try {
      const src = await readFileAsDataUrl(await prepare()),
        captionColor = ink ?? (await captionInk(src)),
        id = Date.now();
      // The picture belongs to the page it was chosen on, not to one opened meanwhile.
      if (visiblePage.current.id !== opened) return;
      setPhotos((items) => replacePagePicture(items, id, src, captionColor));
      setSelected(null);
      setSaveError("");
    } catch (error) {
      setSaveError(error instanceof Error && error.message ? error.message : t("{name} could not be added.", { name }));
    }
  };
  const fillWithFile = useStableCallback((file: File) => fillPage(file.name, () => compressImage(file)));
  const fillWithReady = useStableCallback((ready: ReadyPicture) =>
    fillPage(
      t(ready.name),
      async () => {
        const response = await fetch(`/pictures/${ready.id}.webp`);
        if (!response.ok) throw new Error();
        return new File([await response.blob()], `${ready.id}.webp`, { type: "image/webp" });
      },
      ready.ink,
    ),
  );
  const fillWithPhoto = useStableCallback(async (photo: Photo) => {
    const opened = visiblePage.current.id,
      captionColor = await captionInk(photo.src);
    if (visiblePage.current.id !== opened) return;
    setPhotos((items) => fillPageWith(items, photo.id, captionColor));
    setSelected(null);
  });
  const editPicture = useStableCallback((changes: Partial<Photo>) =>
    setPhotos((items) => items.map((item) => (item.fullPage ? { ...item, ...changes } : item))),
  );
  const loosenPicture = useStableCallback(() => {
    setSelected(picture?.id ?? null);
    setPhotos((items) => items.map((item) => (item.fullPage ? asLoosePhoto(item) : item)));
  });
  const removePicture = useStableCallback(() => setPhotos(loosePhotos));

  const isLocked = (kind: DragKind, id: number) =>
    (kind === "photo" && photos.some((item) => item.id === id && item.locked)) ||
    (kind === "sticker" && placed.some((item) => item.id === id && item.locked)) ||
    (kind === "text" && freeTexts.some((item) => item.id === id && item.locked)) ||
    (kind === "joy" && joyLocked) ||
    (kind === "template" && page.templateLocked === true);
  const objectDrag = useObjectDrag({
    pageRef,
    disabled: drawing,
    isLocked,
    commit: (kind, id, { x, y }) => {
      if (kind === "sticker") setPlaced((a) => a.map((s) => (s.id === id ? { ...s, x, y } : s)));
      else if (kind === "photo") setPhotos((a) => a.map((s) => (s.id === id ? { ...s, x, y } : s)));
      else if (kind === "text") setFreeTexts((a) => a.map((s) => (s.id === id ? { ...s, x, y } : s)));
      else if (kind === "template") setTemplateLayout((layout) => ({ ...layout, x, y }));
      else setJoyPosition({ x, y });
    },
  });
  const { beginDrag } = objectDrag;

  const clearDrawing = useStableCallback(() => {
    clearCanvas();
    setDrawingData("");
    setDrawingAssetId(undefined);
  });
  const editPhoto = useStableCallback((fn: (p: Photo) => Photo) =>
    setPhotos((a) => a.map((p) => (p.id === selected && !p.locked ? fn(p) : p))),
  );
  const bringPhotoFront = useStableCallback(() =>
    editPhoto((p) => ({ ...p, z: Math.max(...photos.map((x) => x.z)) + 1 })),
  );
  const deletePhoto = useStableCallback((photo: Photo) => {
    revokeEncryptedAssetUrl(photo.src);
    setPhotos((a) => a.filter((p) => p.id !== selected));
    setSelected(null);
  });
  const setPhotoLocked = useStableCallback((id: number, locked: boolean) => {
    setPhotos((items) => items.map((item) => (item.id === id ? { ...item, locked } : item)));
    setSelected(locked ? null : id);
    if (!locked) {
      setSelectedSticker(null);
      setSelectedText(null);
    }
  });
  const setStickerLocked = useStableCallback((id: number, locked: boolean) => {
    setPlaced((items) => items.map((item) => (item.id === id ? { ...item, locked } : item)));
    setSelectedSticker(locked ? null : id);
    if (!locked) {
      setSelected(null);
      setSelectedText(null);
    }
  });
  const setTextLocked = useStableCallback((id: number, locked: boolean) => {
    setFreeTexts((items) => items.map((item) => (item.id === id ? { ...item, locked } : item)));
    setSelectedText(locked ? null : id);
    if (!locked) {
      setSelected(null);
      setSelectedSticker(null);
    }
  });
  const selectSticker = useCallback((id: number, fromPointer: boolean) => {
    setSelectedSticker(id);
    if (fromPointer) return;
    setSelected(null);
    setSelectedText(null);
  }, []);
  const selectText = useCallback((id: number, fromPointer: boolean) => {
    setSelectedText(id);
    if (fromPointer) return;
    setSelected(null);
    setSelectedSticker(null);
  }, []);
  const deselectSticker = useCallback(() => setSelectedSticker(null), []);
  const deselectText = useCallback(() => setSelectedText(null), []);
  const hideJoys = useCallback(() => setJoysVisible(false), [setJoysVisible]);
  const changeTemplate = useStableCallback((id: JournalTemplate) => {
    if (id === page.template) return;
    setTemplate(id);
    setTemplateTitle(DEFAULT_TEMPLATE_TITLES[id]);
    // The vision board's goal cards sit in a strip at the bottom; other templates use the centre of the page.
    if (id === "vision" || page.template === "vision")
      setTemplateLayout(id === "vision" ? VISION_TEMPLATE_LAYOUT : DEFAULT_TEMPLATE_LAYOUT);
    // The little-joys card would sit under the collage; the Write tools can show it again.
    if (id === "vision") setJoysVisible(false);
    // A new vision board starts on cork, on this page only. Undo or the paper menu bring the old paper back.
    if (id === "vision" && page.pattern !== CORK_PAPER.pattern) {
      setPattern(CORK_PAPER.pattern);
      setPaperColor(CORK_PAPER.paperColor);
      setTextColor(CORK_PAPER.textColor);
    }
  });
  const arrangePhotos = useStableCallback((layout: CollageLayout) => {
    setDrawing(false);
    setPhotos((items) => [...items.filter((item) => item.fullPage), ...arrangeCollage(loosePhotos(items), layout)]);
  });
  const addAffirmation = useStableCallback(() => {
    setDrawing(false);
    const id = Date.now();
    setFreeTexts((items) => {
      const used = new Set(items.map((item) => item.text));
      const text = VISION_AFFIRMATIONS.find((entry) => !used.has(t(entry))) ?? VISION_AFFIRMATIONS[0];
      return [
        ...items,
        {
          id,
          text: t(text),
          // Spread affirmations across the collage area, clear of the goal strip at the bottom.
          x: 8 + (items.length % 3) * 26,
          y: 44 + (items.length % 2) * 6,
          rotation: items.length % 2 ? 3 : -3,
          size: 24,
          // Above the collage photos too, so the saved page shows the words on top.
          z: Math.max(0, ...items.map((item) => item.z), ...photos.map((photo) => photo.z)) + 1,
        },
      ];
    });
    setSelectedText(id);
    setSelectedSticker(null);
    setSelected(null);
  });
  const onPaperColor = useStableCallback(applyPaperColor);
  const onPaperPattern = useStableCallback(applyPaperPattern);
  const onHideBorders = useStableCallback(applyHideBorders);
  const clearDecorations = () => {
    photos.filter((photo) => !photo.locked && !photo.fullPage).forEach((photo) => revokeEncryptedAssetUrl(photo.src));
    setPlaced((items) => items.filter((item) => item.locked));
    setPhotos((items) => items.filter((item) => item.locked || item.fullPage));
    setSelected(null);
    setSelectedSticker(null);
    clearDrawing();
  };
  const repairPhoto = useStableCallback(async (photo: Photo) => {
    if (!isCloud || !photo.assetId || repairingPhotos.has(photo.id)) return;
    setRepairingPhotos((current) => new Set(current).add(photo.id));
    try {
      const src = await reloadEncryptedAsset(getAccountMasterKey(), activeBook, photo.assetId);
      revokeEncryptedAssetUrl(photo.src);
      setPhotos((items) => items.map((item) => (item.id === photo.id ? { ...item, src, loadError: undefined } : item)));
      setSaveError("");
    } catch (error) {
      recordOperationalEvent("media", "failure", error);
      const message =
        error instanceof Error && error.message.trim()
          ? error.message
          : "The encrypted photo could not be opened on this device. Try again.";
      setPhotos((items) =>
        items.map((item) => (item.id === photo.id ? { ...item, src: "", loadError: message } : item)),
      );
      setSaveError(t("Photo could not be reopened: {detail}", { detail: t(message) }));
    } finally {
      setRepairingPhotos((current) => {
        const next = new Set(current);
        next.delete(photo.id);
        return next;
      });
    }
  });
  const repairAllPhotos = useStableCallback(async () => {
    if (!isCloud) return;
    const currentPages = pagesWithCurrent();
    const targets = currentPages.reduce((total, item) => total + item.photos.filter(hasBrokenPhoto).length, 0);
    if (!targets) return;
    setAssetProgress({ completed: 0, total: targets });
    let completed = 0;
    const repaired = [] as PageData[];
    for (const item of currentPages) {
      const nextPhotos = await repairEncryptedPhotos(getAccountMasterKey(), activeBook, item.photos);
      completed += item.photos.filter(hasBrokenPhoto).length;
      setAssetProgress({ completed, total: targets });
      repaired.push({ ...item, photos: nextPhotos });
    }
    setPages(repaired);
    loadPage(repaired[pageIndex], pageIndex);
    setAssetProgress(null);
    const remaining = repaired.reduce((total, item) => total + item.photos.filter((photo) => photo.loadError).length, 0);
    setSaveError(
      remaining
        ? t("{count} {kind} could not be restored. The encrypted file may be missing.", {
            count: remaining,
            kind: t(remaining === 1 ? "photo" : "photos"),
          })
        : "",
    );
  });

  const active = photos.find((p) => p.id === selected);
  const activeSticker = placed.find((item) => item.id === selectedSticker),
    activeText = freeTexts.find((item) => item.id === selectedText);
  const lockedPhotos = useMemo(() => photos.filter((item) => item.locked), [photos]),
    lockedStickers = useMemo(() => placed.filter((item) => item.locked), [placed]),
    lockedTexts = useMemo(() => freeTexts.filter((item) => item.locked), [freeTexts]);
  const brokenPhotoCount = photos.filter(hasBrokenPhoto).length;
  const spreadStart = Math.floor(pageIndex / 2) * 2,
    companionIndex = pageIndex === spreadStart ? spreadStart + 1 : spreadStart,
    companion = pages[companionIndex];
  const loadingMedia = useRef(new Set<string>());
  useEffect(() => {
    visiblePage.current = { book: activeBook, index: pageIndex, id: pages[pageIndex]?.id };
  }, [activeBook, pageIndex, pages]);
  useEffect(() => {
    if (!isCloud || screen !== "editor" || hydratedBook.current !== activeBook) return;
    const generation = mediaGeneration.current;
    // The open pages first, then the ones a turn would bring into view.
    const indices = singlePage
      ? [pageIndex, pageIndex + 1, pageIndex - 1]
      : [pageIndex, companionIndex, spreadStart + 2, spreadStart + 3, spreadStart - 2, spreadStart - 1];
    for (const index of indices) {
      const target = pages[index];
      if (!target) continue;
      const key = `${generation}:${target.id}`;
      if (loadingMedia.current.has(key)) continue;
      const needsMedia =
        target.photos.some((photo) => photo.assetId && !photo.src && !photo.loadError) ||
        Boolean(target.drawingAssetId && !target.drawingData);
      if (!needsMedia) continue;
      loadingMedia.current.add(key);
      const mergePhotos = (items: Photo[], loaded: PageData) =>
        items.map((photo) => {
          const opened = loaded.photos.find((item) => item.id === photo.id && item.assetId === photo.assetId);
          return opened && !photo.src ? { ...photo, src: opened.src, loadError: opened.loadError } : photo;
        });
      void Promise.resolve()
        .then(() => loadEncryptedPageMedia(getAccountMasterKey(), activeBook, target))
        .then((loaded) => {
          if (mediaGeneration.current !== generation) {
            loaded.photos.forEach((photo) => revokeEncryptedAssetUrl(photo.src));
            revokeEncryptedAssetUrl(loaded.drawingData);
            return;
          }
          setPages((current) =>
            current.map((item, i) =>
              i === index && item.id === target.id
                ? {
                    ...item,
                    photos: mergePhotos(item.photos, loaded),
                    drawingData: item.drawingData || loaded.drawingData,
                  }
                : item,
            ),
          );
          const visible = visiblePage.current;
          if (visible.book === activeBook && visible.index === index && visible.id === target.id) {
            setPhotos((current) => mergePhotos(current, loaded));
            setDrawingData((current) => current || loaded.drawingData);
          }
        })
        .catch((error) => {
          const message =
            error instanceof Error && error.message.trim()
              ? error.message
              : "The encrypted page media could not be opened.";
          setSaveError(message);
        })
        .finally(() => loadingMedia.current.delete(key));
    }
  }, [isCloud, screen, activeBook, pageIndex, companionIndex, spreadStart, singlePage, pages, setPhotos, setDrawingData]);
  const previousTarget = singlePage ? pageIndex - 1 : spreadStart - 2;
  const nextTarget = singlePage ? pageIndex + 1 : spreadStart + 2;

  const turnToward = (direction: TurnSide) => (direction > 0 ? nextTarget : previousTarget);
  const canTurn = (direction: TurnSide) => {
    const target = turnToward(direction);
    return target >= 0 && target < pages.length;
  };
  const turnAgain = useStableCallback(() => {
    const direction = queuedTurn.current;
    queuedTurn.current = 0;
    if (direction && canTurn(direction)) goPage(turnToward(direction));
  });
  useEffect(() => {
    if (turn) startingTurn.current = false;
    else queueMicrotask(turnAgain);
  }, [turn, turnAgain]);
  const turnNext = useStableCallback(() => goPage(nextTarget)),
    turnBack = useStableCallback(() => goPage(previousTarget));
  const pageDrag = usePageDrag({
    disabled: Boolean(turn) || (drawing && !readingMode),
    single: singlePage,
    readingMode,
    pointer: turnPointer,
    onStart: (direction, grip) => {
      if (turn || startingTurn.current || !canTurn(direction)) return false;
      const target = turnToward(direction);
      if (window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) {
        goPage(target);
        return false;
      }
      const next = pagesWithCurrent();
      setPages(next);
      setTurn({ direction, target, grip, held: true, from: pageIndex, pages: next });
      return true;
    },
  });
  const paperOf = (index: number) => pages[index]?.paperColor || "#fffdf7";
  /** Lifted corner of the leaf at `index`; parchment has its own printed frame and drawing needs the whole page. */
  const cornerFor = (index: number, paper: string, pattern: string) => {
    const direction: TurnSide = singlePage || index % 2 ? 1 : -1;
    if (!canTurn(direction) || pattern === "retro" || (drawing && !readingMode)) return null;
    const target = turnToward(direction);
    return (
      <PageCorner
        side={direction > 0 ? "right" : "left"}
        paper={singlePage ? paper : paperOf(direction > 0 ? target : target + 1)}
        under={paperOf(singlePage || direction < 0 ? target : target + 1)}
        onTurn={direction > 0 ? turnNext : turnBack}
      />
    );
  };

  // Autosave. The pages list is rebuilt only when the open page or the list changes;
  // the change signature is computed only when the debounce timer fires.
  const autoSavePages = useMemo(
    () => (pages.length ? pages.map((item, index) => (index === pageIndex ? currentPreview : item)) : [currentPreview]),
    [pages, pageIndex, currentPreview],
  );
  useEffect(() => {
    if (screen !== "editor" || hydratedBook.current !== activeBook) return;
    pagehidePersist.current = () => {
      if (isCloud)
        void writeCloudDraft(
          activeBook,
          autoSavePages,
          theme.name,
          true,
          getAccountMasterKey(),
          revisions.current.get(activeBook),
          getDraftSlot(),
        ).catch(() => undefined);
      else {
        try {
          localStorage.setItem(
            storageKey(activeBook),
            JSON.stringify({
              version: 1,
              pages: autoSavePages,
              theme: theme.name,
              updatedAt: new Date().toISOString(),
            }),
          );
        } catch {
          /* The visible tab reports storage errors during normal saving. */
        }
      }
    };
    if (lastPersisted.current.book !== activeBook)
      lastPersisted.current = { book: activeBook, signature: journalChangeSignature(autoSavePages, theme.name) };
  }, [screen, activeBook, autoSavePages, theme.name, isCloud]);
  useDebouncedEffect(
    () => {
      if (hydratedBook.current !== activeBook) return;
      const signature = journalChangeSignature(autoSavePages, theme.name);
      if (lastPersisted.current.book === activeBook && lastPersisted.current.signature === signature) return;
      void persistPages(autoSavePages);
    },
    [activeBook, autoSavePages, theme.name],
    1000,
    screen === "editor",
  );

  const toggleReadingMode = async () => {
    if (readingMode) {
      setReadingMode(false);
      return;
    }
    if (!(await save())) return;
    setTool("");
    setPagePanelOpen(false);
    setDrawing(false);
    clearSelection();
    setReadingMode(true);
  };

  const topbarActions = {
    onBack: useStableCallback(async () => {
      if (await save()) setScreen("shelf");
    }),
    onUndo: useStableCallback(history.undo),
    onRedo: useStableCallback(history.redo),
    onMovePage: useStableCallback(movePage),
    onDeletePage: useStableCallback(deletePage),
    onGoPage: useStableCallback(goPage),
    onAddPage: useStableCallback(addPage),
    onTogglePagePanel: useCallback(() => setPagePanelOpen((open) => !open), []),
    onToggleReading: useStableCallback(toggleReadingMode),
    onShare: useStableCallback(sharePage),
    onSave: useStableCallback(save),
  };
  const onSelectCompanion = useStableCallback(selectPage);
  const onSelectPhoto = useCallback((id: number) => setSelected(id), []);
  const onRetryUploads = topbarActions.onSave;

  if (screen === "shelf") return <JournalLibrary {...library.libraryProps} />;

  const lineHeight = pageScaledPixels(journalLineHeight(page.fontSize));
  return (
    <main
      className={
        "desk-screen " +
        (readingMode ? "reading-mode " : "") +
        (pagePanelOpen ? "page-panel-open " : "") +
        (tool ? "drawer-open " : "") +
        (selected !== null ? "has-selection " : "") +
        (history.canUndo || history.canRedo ? "has-history" : "")
      }
      style={{ "--ink": theme.color, "--wash": theme.pale } as React.CSSProperties}
    >
      <EditorTopbar
        canUndo={history.canUndo}
        canRedo={history.canRedo}
        pageIndex={pageIndex}
        pageCount={pages.length}
        pageName={page.pageName}
        pageDate={page.pageDate}
        singlePage={singlePage}
        spreadStart={spreadStart}
        previousTarget={previousTarget}
        nextTarget={nextTarget}
        readingMode={readingMode}
        pagePanelOpen={pagePanelOpen}
        saveState={saveState}
        {...topbarActions}
      />
      {saveError && (
        <AppNotice
          message={saveError}
          kind={saveState === "offline" ? "warning" : "error"}
          onRetry={saveState === "error" && !syncConflict ? save : undefined}
          onDismiss={syncConflict ? undefined : () => setSaveError("")}
        />
      )}
      {syncConflict && (
        <section className="sync-conflict-actions" aria-label={t("Keep both versions")}>
          <button type="button" disabled={copyingConflict} onClick={saveConflictCopy}>
            {t(copyingConflict ? "Saving separate copy…" : "Save draft as a separate journal")}
          </button>
          <button type="button" disabled={copyingConflict} onClick={discardConflictDraft}>
            {t(copyingConflict ? "Opening cloud version…" : "Discard my draft and open cloud version")}
          </button>
          <span>{t("The other device's version will stay unchanged.")}</span>
        </section>
      )}
      <PageFinder
        activeIndex={pageIndex}
        onAdd={addPage}
        onSelect={(index) => {
          goPage(index);
          if (singlePage) setPagePanelOpen(false);
        }}
        pages={pages.length ? pages : [currentPreview]}
        query={pageSearch}
        setQuery={setPageSearch}
        onMoveLeft={() => movePage(-1)}
        onMoveRight={() => movePage(1)}
        onDelete={deletePage}
        canMoveLeft={pageIndex > 0}
        canMoveRight={pageIndex < pages.length - 1}
      />
      <div className="workspace">
        <nav className="page-tabs">
          {["Today", "Dreams", "Us", "Ideas"].map((x, i) => (
            <button key={x} className={i === pageIndex ? "active" : ""} onClick={() => i < pages.length && goPage(i)}>
              {t(x)}
            </button>
          ))}
          <button onClick={addPage} aria-label={t("Add page")}>
            ＋
          </button>
        </nav>
        <aside className="toolbox" data-tool={tool}>
          <div className="tool-rail">
            {TOOLS.map((item) => (
              <button
                key={item.id}
                className={tool === item.id ? "active" : ""}
                aria-expanded={tool === item.id}
                onClick={() => {
                  if (item.id === "draw") setDrawing(true);
                  else if (tool !== item.id) setDrawing(false);
                  setTool((current) => (singlePage && current === item.id ? "" : item.id));
                }}
              >
                {item.icon}
                <span>{t(item.n)}</span>
              </button>
            ))}
          </div>
          <div className="tool-drawer">
            <button className="drawer-close" onClick={() => setTool("")} aria-label={t("Close creative drawer")}>
              <X />
            </button>
            <div className="tape">{t("creative drawer")}</div>
            <StickerTools
              activeSticker={activeSticker}
              setPlaced={setPlaced}
              onAdd={addSticker}
              onDeselect={deselectSticker}
            />
            <PaperTools
              template={page.template}
              templateLayout={page.templateLayout}
              templateBorderColor={page.templateBorderColor}
              templateBackground={page.templateBackground}
              templateLocked={page.templateLocked}
              theme={theme}
              paperScope={paperScope}
              paperColor={page.paperColor}
              pattern={page.pattern}
              setters={setters}
              onTemplateChange={changeTemplate}
              photoCount={laidPhotos.length}
              onArrangePhotos={arrangePhotos}
              onAddAffirmation={addAffirmation}
              onAddPhotos={upload}
              onThemeChange={setTheme}
              onPaperScopeChange={setPaperScope}
              onPaperColor={onPaperColor}
              onPaperPattern={onPaperPattern}
              hideBorders={page.hideBorders}
              onHideBorders={onHideBorders}
            />
            <WriteTools
              font={page.font}
              fontSize={page.fontSize}
              textColor={page.textColor}
              joysVisible={page.joysVisible}
              joyTitle={page.joyTitle}
              joyColor={page.joyColor}
              joyTextColor={page.joyTextColor}
              joyLocked={joyLocked}
              setters={setters}
            />
            <PhotoTools
              assetProgress={assetProgress}
              brokenPhotoCount={brokenPhotoCount}
              showRetryUploads={saveState === "error" && photos.some((photo) => !photo.assetId)}
              active={active}
              onUpload={upload}
              onRepairAll={repairAllPhotos}
              onRetryUploads={onRetryUploads}
              onEdit={editPhoto}
              onBringFront={bringPhotoFront}
              onDelete={deletePhoto}
            />
            <PagePictureTools
              picture={picture}
              selectedPhoto={active}
              pageName={displayPageName(page.pageName, t)}
              pageDate={page.pageDate}
              onPageName={setPageName}
              onPageDate={setPageDate}
              onReady={fillWithReady}
              onFile={fillWithFile}
              onFill={fillWithPhoto}
              onEdit={editPicture}
              onLoosen={loosenPicture}
              onRemove={removePicture}
            />
            <LockPanel
              tool={tool}
              activePhoto={active}
              activeSticker={activeSticker}
              activeText={activeText}
              lockedPhotos={lockedPhotos}
              lockedStickers={lockedStickers}
              lockedTexts={lockedTexts}
              onPhotoLock={setPhotoLocked}
              onStickerLock={setStickerLocked}
              onTextLock={setTextLocked}
            />
            <DrawTools
              penType={penType}
              penColor={penColor}
              drawing={drawing}
              activeText={activeText}
              setPenType={setPenType}
              setPenColor={setPenColor}
              setDrawing={setDrawing}
              setFreeTexts={setFreeTexts}
              onAddFreeText={addFreeText}
              onClearDrawing={clearDrawing}
              onDeselectText={deselectText}
            />
            <Button variant="ghost" className="clear-button" onClick={clearDecorations}>
              <RotateCcw size={15} /> {t("Clear unlocked decorations")}
            </Button>
          </div>
        </aside>
        <section className="journal-shell">
          <div
            className={"book-spread" + (singlePage ? " single-page" : "") + (turn ? " turning" : "")}
            style={{ "--cover-edge": coverEdgeColor(books.find((book) => book.id === activeBook)) } as React.CSSProperties}
            {...pageDrag}
          >
            <PageBinding before={spreadStart} after={Math.max(0, pages.length - spreadStart - 2)} />
            {!singlePage && (
              <CompanionPage
                page={companion}
                index={companionIndex}
                readingMode={readingMode}
                onSelect={onSelectCompanion}
                onAddPage={topbarActions.onAddPage}
                corner={companion && cornerFor(companionIndex, companion.paperColor, pagePicture(companion.photos) ? "plain" : companion.pattern)}
              />
            )}
            <div
              className={
                "journal-page active-leaf side-" +
                (pageIndex % 2 ? "right " : "left ") +
                paperClasses(page, page.paperColor === DARK_PAPER) +
                (page.hideBorders ? "borderless " : "") +
                (drawing && !readingMode ? "drawing-mode " : "")
              }
              style={{ backgroundColor: page.paperColor, "--page-text-color": pageInk(page) } as React.CSSProperties}
              ref={pageRef}
              onDragOver={(event) => {
                if (!readingMode) event.preventDefault();
              }}
              onDrop={(event) => {
                if (!readingMode) dropCatalogSticker(event);
              }}
              onPointerMove={(event) => {
                if (!readingMode) objectDrag.moveDrag(event);
              }}
              onPointerUp={objectDrag.endDrag}
              onPointerCancel={objectDrag.endDrag}
              onPointerLeave={objectDrag.endDrag}
            >
              {picture && (
                <PagePicture
                  photo={picture}
                  onMove={tool === "photos" && !readingMode && !drawing ? editPicture : undefined}
                  onRepair={repairPhoto}
                  repairing={repairingPhotos.has(picture.id)}
                />
              )}
              <span className="companion-number">{pageIndex + 1}</span>
              {readingMode ? (
                <div className="page-identity saved-identity">
                  <label>
                    <span>{t("Page name")}</span>
                    <em>{displayPageName(page.pageName, t)}</em>
                  </label>
                  <label>
                    <span>{t("Date")}</span>
                    <em>{page.pageDate || t("No date")}</em>
                  </label>
                </div>
              ) : (
                <div className="page-identity">
                  <label>
                    <span>{t("Page name")}</span>
                    <input
                      value={displayPageName(page.pageName, t)}
                      onChange={(e) => setPageName(e.target.value)}
                      placeholder={t("Today, Dreams, Us…")}
                    />
                  </label>
                  <label>
                    <span>{t("Date")}</span>
                    <input type="date" value={page.pageDate} onChange={(e) => setPageDate(e.target.value)} />
                  </label>
                </div>
              )}
              <div className="date-row">
                <span>{page.pageDate ? formatPageDate(page.pageDate, language) : t("Undated page")}</span>
              </div>
              {readingMode ? (
                <div className="journal-title saved-title">{showUserText(t, page.title)}</div>
              ) : (
                <textarea
                  className="journal-title"
                  rows={2}
                  aria-label={t("Page title")}
                  value={showUserText(t, page.title)}
                  onChange={(e) => setTitle(e.target.value)}
                />
              )}
              <div className="content-grid">
                <div className={"writing-area font-" + page.font}>
                  {readingMode ? (
                    <div
                      className="saved-note"
                      style={
                        {
                          fontSize: pageScaledPixels(page.fontSize),
                          color: page.textColor,
                          "--journal-font-size": pageScaledPixels(page.fontSize),
                          "--journal-line-height": lineHeight,
                        } as React.CSSProperties
                      }
                    >
                      {page.note || t("Write freely…")}
                    </div>
                  ) : (
                    <Textarea
                      style={
                        {
                          fontSize: pageScaledPixels(page.fontSize),
                          color: page.textColor,
                          "--journal-font-size": pageScaledPixels(page.fontSize),
                          "--journal-line-height": lineHeight,
                        } as React.CSSProperties
                      }
                      value={page.note}
                      onChange={(e) => setNote(e.target.value)}
                      placeholder={
                        t("Write freely…") +
                        "\n\n" +
                        t("What made you smile today?") +
                        "\n" +
                        t("What are you dreaming about?")
                      }
                    />
                  )}
                </div>
                {page.joysVisible && (
                  <JoyCard
                    joys={page.joys}
                    locked={joyLocked}
                    position={page.joyPosition}
                    title={page.joyTitle}
                    color={page.joyColor}
                    textColor={page.joyTextColor}
                    readingMode={readingMode}
                    setJoys={setJoys}
                    onHide={hideJoys}
                    beginDrag={beginDrag}
                  />
                )}
              </div>
              <blockquote>“{t("collect moments, not things")}”</blockquote>
              <TemplateEditorLayer
                page={page}
                readingMode={readingMode}
                setters={setters}
                onTitleChange={setTemplateHeading}
                beginDrag={beginDrag}
              />
              <canvas
                ref={canvasRef}
                className="drawing-canvas"
                onPointerDown={startDraw}
                onPointerMove={draw}
                onPointerUp={finishDrawing}
                onPointerCancel={finishDrawing}
                onLostPointerCapture={finishDrawing}
              />
              <PhotoLayer
                photos={laidPhotos}
                selected={selected}
                readingMode={readingMode}
                repairingPhotos={repairingPhotos}
                onSelect={onSelectPhoto}
                beginDrag={beginDrag}
                onRepair={repairPhoto}
              />
              <StickerLayer
                stickers={placed}
                selected={selectedSticker}
                readingMode={readingMode}
                onSelect={selectSticker}
                beginDrag={beginDrag}
              />
              <FreeTextLayer
                texts={freeTexts}
                selected={selectedText}
                readingMode={readingMode}
                setTexts={setFreeTexts}
                onSelect={selectText}
                beginDrag={beginDrag}
              />
              {cornerFor(pageIndex, page.paperColor, picture ? "plain" : page.pattern)}
            </div>
            {turn && <PageTurnLayer turn={turn} single={singlePage} pointer={turnPointer} onDone={finishTurn} />}
          </div>
          {!readingMode && (drawing || !singlePage) && (
            <p className="hint">
              {t(
                drawing
                  ? "Draw directly on the page. Turn drawing off to move items."
                  : "Tap either page to edit it. Move forward to open the next two pages.",
              )}
            </p>
          )}
        </section>
      </div>
    </main>
  );
}

/** The open page's template, wired to the page's setters. */
function TemplateEditorLayer({
  page,
  readingMode,
  setters,
  onTitleChange,
  beginDrag,
}: {
  page: ReturnType<typeof usePageState>["page"];
  readingMode: boolean;
  setters: ReturnType<typeof usePageState>["setters"];
  onTitleChange: (title: string) => void;
  beginDrag: ReturnType<typeof useObjectDrag>["beginDrag"];
}) {
  const { setTrackerChecks, setTodoItems, setMoodEntries, setWeeklyNotes, setVisionGoals } = setters;
  return (
    <JournalTemplateLayer
      template={page.template}
      title={page.templateTitle}
      backgroundVisible={page.templateBackground}
      borderColor={page.templateBorderColor}
      checks={page.trackerChecks}
      todoItems={page.todoItems}
      moodEntries={page.moodEntries}
      weeklyNotes={page.weeklyNotes}
      visionGoals={page.visionGoals}
      layout={page.templateLayout}
      readOnly={readingMode}
      onMoveStart={(e) => beginDrag(e, "template", 0)}
      onTitleChange={onTitleChange}
      onToggle={(index) =>
        setTrackerChecks(items => {
          const next = [...items];
          next[index] = !next[index];
          return next;
        })
      }
      onTodoAdd={() => setTodoItems(items => [...items, { id: Date.now(), text: "", done: false }])}
      onTodoChange={(id, text) =>
        setTodoItems(items => items.map((item) => (item.id === id ? { ...item, text } : item)))
      }
      onTodoToggle={(id) =>
        setTodoItems(items => items.map((item) => (item.id === id ? { ...item, done: !item.done } : item)))
      }
      onTodoDelete={(id) => setTodoItems(items => items.filter((item) => item.id !== id))}
      onMoodChange={(index, entry) =>
        setMoodEntries(items => {
          const next = [...items];
          next[index] = entry;
          return next;
        })
      }
      onVisionAdd={(category) => setVisionGoals((goals) => addVisionGoal(goals, category))}
      onVisionChange={(id, text) => setVisionGoals((goals) => goals.map((goal) => (goal.id === id ? { ...goal, text } : goal)))}
      onVisionToggle={(id) =>
        setVisionGoals((goals) => goals.map((goal) => (goal.id === id ? { ...goal, done: !goal.done } : goal)))
      }
      onVisionDelete={(id) => setVisionGoals((goals) => pinVisionGoals(goals).filter((goal) => goal.id !== id))}
      onVisionMove={(id, patch) => setVisionGoals((goals) => pinVisionGoals(goals).map((goal) => (goal.id === id ? { ...goal, ...patch } : goal)))}
      onVisionColor={(id, color) => setVisionGoals((goals) => pinVisionGoals(goals).map((goal) => (goal.id === id ? { ...goal, color } : goal)))}
      onWeeklyChange={(index, note) =>
        setWeeklyNotes(items => {
          const next = [...items];
          next[index] = note;
          return next;
        })
      }
    />
  );
}
