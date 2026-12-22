export const JOURNAL_COVER_IDS = ["journal-1", "journal-2", "journal-3", "journal-4", "journal-5", "journal-6", "journal-7", "journal-8", "journal-9", "journal-10", "journal-11", "journal-12", "journal-13"] as const;
export type JournalCover = typeof JOURNAL_COVER_IDS[number];
export type Book = { id: string; title: string; tone: string; label: string; cover?: JournalCover };
export type PageId = string | number;
export type Sticker = { id: number; value: string; x: number; y: number; rotation: number; size?: number; z?: number; opacity?: number; kind?: "sticker" | "tape"; category?: string; locked?: boolean };
export type Photo = { id: number; src: string; assetId?: string; loadError?: string; x: number; y: number; rotation: number; framed: boolean; z: number; size: number; shape: "square" | "round" | "soft" | "wavy"; locked?: boolean;
  /** The photo fills the whole page like a cover (lib/page-picture.ts). The fields below only apply then. */
  fullPage?: boolean;
  /** Part of the picture kept in view, in percent, and how far it is enlarged (1 to 3). */
  focusX?: number; focusY?: number; zoom?: number;
  /** Whether the page title is shown on the picture, and its colour. */
  caption?: "none" | "title" | "label"; captionColor?: string };
export type Joy = { id: number; text: string; done: boolean };
export type FreeText = { id: number; text: string; x: number; y: number; rotation: number; size: number; z: number; locked?: boolean };
export type JournalTemplate = "free" | "habit" | "mood" | "weekly" | "todo" | "vision";
export const VISION_CATEGORIES = ["health", "career", "travel", "love", "growth", "home", "money", "fun"] as const;
export type VisionCategory = typeof VISION_CATEGORIES[number];
/** A goal note. x/y (page %), width (page %) and color are optional: a note without them sits in an automatic spot. */
export type VisionGoal = { id: number; category: VisionCategory; text: string; done: boolean; x?: number; y?: number; width?: number; color?: string };
export type TodoItem = { id: number; text: string; done: boolean };
export type MoodEntry = { marker: string; color: string };
export type PageData = {
  id: PageId;
  pageName: string;
  pageDate: string;
  title: string;
  note: string;
  placed: Sticker[];
  photos: Photo[];
  drawingData: string;
  drawingAssetId?: string;
  joys: Joy[];
  joysVisible: boolean;
  joyLocked?: boolean;
  joyPosition?: { x: number; y: number };
  joyTitle?: string;
  joyColor?: string;
  joyTextColor?: string;
  template?: JournalTemplate;
  templateTitle?: string;
  templateBackground?: boolean;
  /** Pins the tracker/planner template so it cannot be dragged by accident. */
  templateLocked?: boolean;
  templateBorderColor?: string;
  trackerChecks?: boolean[];
  todoItems?: TodoItem[];
  moodEntries?: MoodEntry[];
  weeklyNotes?: string[];
  visionGoals?: VisionGoal[];
  templateLayout?: { x: number; y: number; width: number; height: number };
  freeTexts?: FreeText[];
  /** Hides the margin line and the header rule. Missing = false. */
  hideBorders?: boolean;
  pattern: string;
  paperColor: string;
  font: string;
  fontSize: number;
  textColor: string;
};

export type JournalDocument = { version: 2; pages: PageData[]; theme: string; updatedAt: string; pendingSync?: boolean; baseRevision?: number; draftToken?: string; draftSlot?: string };
