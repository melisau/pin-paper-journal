import type { Book, JournalCover } from "@/lib/journal-model";

/** Colour of each ready-made cover, for the edge that shows around an open journal. */
const COVER_COLORS: Record<JournalCover, string> = {
  "journal-1": "#5b2a1c",
  "journal-2": "#5b2a1f",
  "journal-3": "#24344f",
  "journal-4": "#c98f82",
  "journal-5": "#d3a544",
  "journal-6": "#dcc988",
  "journal-7": "#55202a",
  "journal-8": "#201f1f",
  "journal-9": "#43291f",
  "journal-10": "#cba9bc",
  "journal-11": "#a3b7da",
  "journal-12": "#adbfa9",
  "journal-13": "#1f4d36",
};
const TONE_COLORS: Record<string, string> = { rose: "#8f5560", sage: "#6f7f66", blue: "#5d7590" };

export function coverEdgeColor(book: Pick<Book, "cover" | "tone"> | undefined) {
  return (book?.cover && COVER_COLORS[book.cover]) || TONE_COLORS[book?.tone ?? ""] || "#5a2430";
}
