export type Language = "en" | "tr";

export const LANGUAGE_STORAGE_KEY = "pin-paper-language";

/**
 * Runs in <head> before first paint. Turkish visitors get the page hidden until the
 * Turkish dictionary has loaded, so they never see English text flash first. The
 * timeout guarantees the page appears even if the chunk cannot be fetched.
 */
export const LANGUAGE_BOOTSTRAP = `try{var s=localStorage.getItem(${JSON.stringify(LANGUAGE_STORAGE_KEY)});if(s==="tr"||(s!=="en"&&/^tr\\b/i.test(navigator.language||""))){var d=document.documentElement;d.lang="tr";d.setAttribute("data-i18n-pending","");setTimeout(function(){d.removeAttribute("data-i18n-pending")},3000)}}catch(e){}`;

/** Saved choice wins; on a first visit a Turkish browser gets Turkish. Same rule as LANGUAGE_BOOTSTRAP. */
export function preferredLanguage(): Language {
  let saved: string | null = null;
  try { saved = localStorage.getItem(LANGUAGE_STORAGE_KEY); } catch { /* Storage can be blocked. */ }
  if (saved === "tr" || saved === "en") return saved;
  return /^tr\b/i.test(typeof navigator !== "undefined" ? navigator.language || "" : "") ? "tr" : "en";
}

function revealPage() {
  if (typeof document !== "undefined") requestAnimationFrame(() => document.documentElement.removeAttribute("data-i18n-pending"));
}

let turkish: Record<string, string> | null = null;
let loading: Promise<void> | null = null;
const listeners = new Set<() => void>();

/** Loads the Turkish dictionary once, as its own shared chunk. English needs nothing. */
export function loadDictionary(language: Language): Promise<void> {
  if (language !== "tr" || turkish) return Promise.resolve();
  loading ??= import("@/lib/i18n-tr").then(module => { turkish = module.turkish; listeners.forEach(listener => listener()); revealPage(); }, () => { loading = null; revealPage(); });
  return loading;
}

export function dictionaryLoaded() { return turkish !== null; }
export function subscribeDictionary(listener: () => void) { listeners.add(listener); return () => { listeners.delete(listener); }; }

export function translate(language: Language, source: string, values?: Record<string, string | number>) {
  const template = language === "tr" ? turkish?.[source] ?? source : source;
  return values ? template.replace(/\{(\w+)\}/g, (_, key: string) => String(values[key] ?? `{${key}}`)) : template;
}
