export type Theme = "light" | "dark";
export const THEME_STORAGE_KEY = "pin-paper-theme:v1";
export const THEME_EVENT = "pin-paper-theme-change";

// Runs before the first paint. Only a theme preference is stored, never journal data.
export const THEME_BOOTSTRAP = `(function(){var theme;try{theme=localStorage.getItem('${THEME_STORAGE_KEY}')}catch(e){}if(theme!=='light'&&theme!=='dark'){theme=window.matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light'}document.documentElement.dataset.theme=theme})();`;

export function applyTheme(theme: Theme) {
  document.documentElement.dataset.theme = theme;
  delete document.documentElement.dataset.themeChoice;
  try { localStorage.setItem(THEME_STORAGE_KEY, theme); } catch { /* Keep the choice in memory if storage is unavailable. */ }
  window.dispatchEvent(new Event(THEME_EVENT));
}

export type ThemeChoice = Theme | "system";

export function systemTheme(): Theme {
  return window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
}

/** The saved choice; anything else (or blocked storage) means "follow the device". */
export function readThemeChoice(): ThemeChoice {
  try {
    const saved = localStorage.getItem(THEME_STORAGE_KEY);
    if (saved === "light" || saved === "dark") return saved;
  } catch { /* Fall through to system. */ }
  return "system";
}

export function applyThemeChoice(choice: ThemeChoice) {
  if (choice !== "system") return applyTheme(choice);
  try { localStorage.removeItem(THEME_STORAGE_KEY); } catch { /* Keep following the device. */ }
  document.documentElement.dataset.theme = systemTheme();
  document.documentElement.dataset.themeChoice = "system";
  window.dispatchEvent(new Event(THEME_EVENT));
}
