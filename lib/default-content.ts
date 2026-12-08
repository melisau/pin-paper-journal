/**
 * Texts the app writes into a journal itself (first page, starter list, sample
 * covers). Only these are shown through the translation function; anything else
 * is what the person typed and must be displayed exactly as saved.
 */
const DEFAULT_CONTENT = new Set([
  "Today", "Today, I want to remember…", "A fresh page…", "little joys", "notes",
  "slow mornings", "good music", "something sweet",
  "Untitled Journal", "My August Journal", "Wedding Memories", "Little Things", "summer notes", "our story", "everyday magic",
]);

export function isDefaultContent(value: string) {
  return DEFAULT_CONTENT.has(value);
}

/** Translate built-in starter text; return user-written text untouched. */
export function showUserText(t: (source: string) => string, value: string) {
  return isDefaultContent(value) ? t(value) : value;
}
