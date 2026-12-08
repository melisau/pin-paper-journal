import { showUserText } from "@/lib/default-content";
import type { Book, JournalTemplate, Joy, PageData } from "@/lib/journal-model";
import { CORK_PAPER, normalizeVisionGoals } from "@/lib/vision-board";

export const themes = [
  { name: "Blush", color: "#df9b9b", pale: "#f8e9e5" },
  { name: "Sage", color: "#76947a", pale: "#e7eee3" },
  { name: "Sky", color: "#7897b5", pale: "#e5eef5" },
  { name: "Butter", color: "#c39b43", pale: "#f7efd6" },
  { name: "Lilac", color: "#907ba6", pale: "#eee8f3" },
];
export type EditorTheme = (typeof themes)[number];

export const penPalette = ["#5b4b43", "#a96f69", "#d79b9b", "#d9bd72", "#91a58f", "#86a7b2", "#9485a7", "#b5917f"];
export const paperModes = [
  { name: "Pure white", color: "#ffffff" },
  { name: "Soft ivory", color: "#fffaf0" },
  { name: "Enzo", color: "#e8dfd0" },
  { name: "Midnight black", color: "#11100f" },
];
export const DARK_PAPER = "#11100f";
export const DEFAULT_TEMPLATE_LAYOUT = { x: 12, y: 31, width: 79, height: 57 };
export const DEFAULT_TEMPLATE_BORDER = "#cdbfb1";
export const DEFAULT_TEMPLATE_TITLES: Record<JournalTemplate, string> = {
  free: "",
  habit: "Habit tracker",
  mood: "Mood tracker",
  weekly: "Weekly plan",
  todo: "To-do list",
  vision: "Vision board",
};
export const DEFAULT_JOY_POSITION = { x: 53, y: 61 };
export type PenType = "fine" | "pencil" | "highlighter" | "brush" | "eraser";

export const DEFAULT_BOOKS: Book[] = [
  { id: "august", title: "My August Journal", tone: "rose", label: "summer notes" },
  { id: "wedding", title: "Wedding Memories", tone: "sage", label: "our story" },
  { id: "little", title: "Little Things", tone: "blue", label: "everyday magic" },
];
export const BOOKS_STORAGE_KEY = "pin-paper-journal-books";
export const storageKey = (bookId: string) => (bookId === "august" ? "pin-paper-journal" : `pin-paper-journal-${bookId}`);

const today = () => new Date().toISOString().slice(0, 10);
const defaultJoys = (): Joy[] => [
  { id: 1, text: "slow mornings", done: false },
  { id: 2, text: "good music", done: false },
  { id: 3, text: "something sweet", done: false },
];

/** Everything on the open page that the editor can change. The page id lives in the journal's page list. */
export type EditablePage = Required<Omit<PageData, "id" | "drawingAssetId">> & { drawingAssetId?: string };

function basePage(): EditablePage {
  return {
    pageName: "Today",
    pageDate: today(),
    title: "Today, I want to remember…",
    note: "",
    placed: [],
    photos: [],
    drawingData: "",
    drawingAssetId: undefined,
    joys: defaultJoys(),
    joysVisible: true,
    joyLocked: false,
    joyPosition: DEFAULT_JOY_POSITION,
    joyTitle: "little joys",
    joyColor: "#eee2a9",
    joyTextColor: "#66564b",
    template: "free",
    templateTitle: "",
    templateBackground: true,
    templateLocked: false,
    templateBorderColor: DEFAULT_TEMPLATE_BORDER,
    trackerChecks: [],
    todoItems: [],
    moodEntries: [],
    weeklyNotes: [],
    visionGoals: [],
    templateLayout: DEFAULT_TEMPLATE_LAYOUT,
    freeTexts: [],
    pattern: "lined",
    hideBorders: false,
    paperColor: "#fffdf7",
    font: "hand",
    fontSize: 18,
    textColor: "#66564b",
  };
}

/** The demo page shown before any journal has been opened. */
export function initialEditablePage(): EditablePage {
  return {
    ...basePage(),
    placed: [
      { id: 1, value: "🌼", x: 84, y: 12, rotation: 8 },
      { id: 2, value: "🎀", x: 8, y: 72, rotation: -8 },
    ],
  };
}

/** An empty journal's first page. */
export function resetEditablePage(): EditablePage {
  return basePage();
}

/** Reads the first page of stored or legacy journal JSON, filling every missing field. */
// eslint-disable-next-line @typescript-eslint/no-explicit-any -- stored journals may be any older shape.
export function editablePageFromStored(first: any): EditablePage {
  return {
    pageName: first.pageName || "Today",
    pageDate: first.pageDate || today(),
    note: first.note || "",
    title: first.title || "Today, I want to remember…",
    placed: first.placed || [],
    photos:
      first.photos ||
      (first.photo
        ? [{ id: 1, src: first.photo, x: 60, y: 30, rotation: 2, framed: true, z: 1, size: 180, shape: "square" }]
        : []),
    freeTexts: first.freeTexts || [],
    template: first.template || "free",
    templateTitle: first.templateTitle || DEFAULT_TEMPLATE_TITLES[first.template as JournalTemplate] || "",
    templateBackground: first.templateBackground !== false,
    templateLocked: first.templateLocked === true,
    templateBorderColor: first.templateBorderColor || DEFAULT_TEMPLATE_BORDER,
    trackerChecks: first.trackerChecks || [],
    todoItems: first.todoItems || [],
    moodEntries: first.moodEntries || [],
    weeklyNotes: first.weeklyNotes || [],
    visionGoals: normalizeVisionGoals(first.visionGoals),
    templateLayout: first.templateLayout || DEFAULT_TEMPLATE_LAYOUT,
    drawingData: first.drawingData || "",
    drawingAssetId: first.drawingAssetId,
    joys: first.joys || [],
    joysVisible: first.joysVisible !== false,
    joyLocked: first.joyLocked === true,
    joyPosition: first.joyPosition || DEFAULT_JOY_POSITION,
    joyTitle: first.joyTitle || "little joys",
    joyColor: first.joyColor || "#eee2a9",
    joyTextColor: first.joyTextColor || "#66564b",
    pattern: first.pattern || "lined",
    hideBorders: first.hideBorders === true,
    paperColor: first.paperColor || "#fffdf7",
    font: first.font || "hand",
    fontSize: first.fontSize || 18,
    textColor: first.textColor || "#66564b",
  };
}

/** Opens a page that is already in the journal's page list. */
export function editablePageFromPage(p: PageData, index: number): EditablePage {
  return {
    pageName: p.pageName || `Page ${index + 1}`,
    pageDate: p.pageDate || "",
    title: p.title,
    note: p.note,
    placed: p.placed,
    photos: p.photos,
    freeTexts: p.freeTexts || [],
    template: p.template || "free",
    templateTitle: p.templateTitle || DEFAULT_TEMPLATE_TITLES[p.template || "free"],
    templateBackground: p.templateBackground !== false,
    templateLocked: p.templateLocked === true,
    templateBorderColor: p.templateBorderColor || DEFAULT_TEMPLATE_BORDER,
    trackerChecks: p.trackerChecks || [],
    todoItems: p.todoItems || [],
    moodEntries: p.moodEntries || [],
    weeklyNotes: p.weeklyNotes || [],
    visionGoals: p.visionGoals || [],
    templateLayout: p.templateLayout || DEFAULT_TEMPLATE_LAYOUT,
    drawingData: p.drawingData,
    drawingAssetId: p.drawingAssetId,
    joys: p.joys || [],
    joysVisible: p.joysVisible !== false,
    joyLocked: p.joyLocked === true,
    joyPosition: p.joyPosition || DEFAULT_JOY_POSITION,
    joyTitle: p.joyTitle || "little joys",
    joyColor: p.joyColor || "#eee2a9",
    joyTextColor: p.joyTextColor || "#66564b",
    pattern: p.pattern,
    hideBorders: p.hideBorders === true,
    paperColor: p.paperColor,
    font: p.font,
    fontSize: p.fontSize,
    textColor: p.textColor,
  };
}

/** A fresh page that keeps the current paper and writing style. */
export function blankPage(
  pageNumber: number,
  style: Pick<PageData, "pattern" | "hideBorders" | "paperColor" | "font" | "fontSize" | "textColor">,
): PageData {
  return {
    id: crypto.randomUUID(),
    pageName: `Page ${pageNumber}`,
    pageDate: today(),
    title: "A fresh page…",
    note: "",
    placed: [],
    photos: [],
    freeTexts: [],
    template: "free",
    templateTitle: "",
    templateBackground: true,
    templateLocked: false,
    templateBorderColor: DEFAULT_TEMPLATE_BORDER,
    trackerChecks: [],
    todoItems: [],
    moodEntries: [],
    weeklyNotes: [],
    visionGoals: [],
    templateLayout: DEFAULT_TEMPLATE_LAYOUT,
    drawingData: "",
    joys: [],
    joysVisible: true,
    joyLocked: false,
    joyPosition: DEFAULT_JOY_POSITION,
    joyTitle: "little joys",
    joyColor: "#eee2a9",
    joyTextColor: "#66564b",
    // Cork belongs to a vision board; the next page goes back to writing paper.
    ...(style.pattern === CORK_PAPER.pattern
      ? { pattern: "lined", paperColor: "#fffdf7", textColor: "#66564b" }
      : { pattern: style.pattern, paperColor: style.paperColor, textColor: style.textColor }),
    hideBorders: style.hideBorders === true,
    font: style.font,
    fontSize: style.fontSize,
  };
}

export function displayPageName(name: string, t: (source: string) => string) {
  return /^Page \d+$/.test(name) ? `${t("Page")} ${name.slice(5)}` : showUserText(t, name);
}

export function formatPageDate(date: string, language: string) {
  return new Intl.DateTimeFormat(language, { weekday: "long", month: "long", day: "numeric" }).format(
    new Date(date + "T12:00:00"),
  );
}

export function journalLineHeight(fontSize: number) {
  return Math.max(32, Math.ceil(fontSize * 1.55));
}

export function hasBrokenPhoto(photo: PageData["photos"][number]) {
  return Boolean(photo.assetId && (!photo.src || photo.loadError));
}
