export type Language = "en" | "tr";

export const LANGUAGE_STORAGE_KEY = "pin-paper-language";

let turkish: Record<string, string> | null = null;
let loading: Promise<void> | null = null;
const listeners = new Set<() => void>();

/** Loads the Turkish dictionary once, as its own shared chunk. English needs nothing. */
export function loadDictionary(language: Language): Promise<void> {
  if (language !== "tr" || turkish) return Promise.resolve();
  loading ??= import("@/lib/i18n-tr").then(module => { turkish = module.turkish; listeners.forEach(listener => listener()); }, () => { loading = null; });
  return loading;
}

export function dictionaryLoaded() { return turkish !== null; }
export function subscribeDictionary(listener: () => void) { listeners.add(listener); return () => { listeners.delete(listener); }; }

export function translate(language: Language, source: string, values?: Record<string, string | number>) {
  const template = language === "tr" ? turkish?.[source] ?? source : source;
  return values ? template.replace(/\{(\w+)\}/g, (_, key: string) => String(values[key] ?? `{${key}}`)) : template;
}
