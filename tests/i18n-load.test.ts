import { describe, expect, it } from "vitest";
import { LANGUAGE_BOOTSTRAP, LANGUAGE_STORAGE_KEY, dictionaryLoaded, loadDictionary, translate } from "@/lib/i18n";

describe("on-demand Turkish dictionary", () => {
  it("hides the page for Turkish visitors until the dictionary is loaded, then reveals it", async () => {
    localStorage.setItem(LANGUAGE_STORAGE_KEY, "tr");
    new Function(LANGUAGE_BOOTSTRAP)();
    expect(document.documentElement.hasAttribute("data-i18n-pending")).toBe(true);
    expect(document.documentElement.lang).toBe("tr");
    expect(translate("tr", "Start writing")).toBe("Start writing");
    await loadDictionary("tr");
    expect(dictionaryLoaded()).toBe(true);
    expect(translate("tr", "Start writing")).toBe("Yazmaya başla");
    await new Promise(resolve => requestAnimationFrame(() => resolve(null)));
    expect(document.documentElement.hasAttribute("data-i18n-pending")).toBe(false);
  });
  it("leaves English visitors untouched", () => {
    document.documentElement.removeAttribute("data-i18n-pending");
    localStorage.setItem(LANGUAGE_STORAGE_KEY, "en");
    new Function(LANGUAGE_BOOTSTRAP)();
    expect(document.documentElement.hasAttribute("data-i18n-pending")).toBe(false);
  });
});
