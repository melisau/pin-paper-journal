import type { Language } from "@/lib/i18n";

/** "142 pages" / "142 sayfa". */
export function formatPageCount(language: Language, count: number) {
  return language === "tr" ? `${count} sayfa` : `${count} ${count === 1 ? "page" : "pages"}`;
}

/** "yesterday", "3 days ago", "last week", or a short date for anything older than a month. */
export function formatUpdated(language: Language, iso: string, now = new Date()) {
  const then = new Date(iso);
  if (Number.isNaN(then.getTime())) return "";
  const startOfDay = (d: Date) => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
  const days = Math.round((startOfDay(now) - startOfDay(then)) / 86_400_000);
  const rtf = new Intl.RelativeTimeFormat(language, { numeric: "auto" });
  if (days <= 0) return rtf.format(0, "day");
  if (days < 7) return rtf.format(-days, "day");
  if (days < 30) return rtf.format(-Math.floor(days / 7), "week");
  return new Intl.DateTimeFormat(language, { day: "numeric", month: "short", year: then.getFullYear() === now.getFullYear() ? undefined : "numeric" }).format(then);
}

export type LibrarySort = "updated" | "created" | "alphabetical";

type Sortable = { id: string; title: string };
type Stats = Record<string, { createdAt: string; updatedAt: string } | undefined>;

/** Sorts a copy; journals without dates keep their saved order after dated ones. */
export function sortBooks<T extends Sortable>(books: T[], sort: LibrarySort, stats: Stats, language: Language): T[] {
  const copy = [...books];
  if (sort === "alphabetical") return copy.sort((a, b) => a.title.localeCompare(b.title, language));
  const key = sort === "updated" ? "updatedAt" : "createdAt";
  const time = (book: T) => { const value = stats[book.id]?.[key]; return value ? new Date(value).getTime() : Number.NEGATIVE_INFINITY; };
  return copy.sort((a, b) => time(b) - time(a));
}
