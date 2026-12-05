"use client";
import { useEffect, useId, useRef, useState } from "react";
import { Settings2 } from "lucide-react";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";

/** Language and theme, kept out of the writing tools in a small top-bar menu. */
export function EditorSettings() {
  const { t } = useLanguage();
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  const triggerRef = useRef<HTMLButtonElement>(null);
  const panelId = useId();

  useEffect(() => {
    if (!open) return;
    const onPointerDown = (event: PointerEvent) => {
      if (!rootRef.current?.contains(event.target as Node)) setOpen(false);
    };
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      setOpen(false);
      triggerRef.current?.focus();
    };
    document.addEventListener("pointerdown", onPointerDown);
    document.addEventListener("keydown", onKeyDown);
    return () => {
      document.removeEventListener("pointerdown", onPointerDown);
      document.removeEventListener("keydown", onKeyDown);
    };
  }, [open]);

  return (
    <div className="editor-settings" ref={rootRef}>
      <button
        ref={triggerRef}
        type="button"
        className="editor-settings-trigger"
        aria-label={t("Display settings")}
        title={t("Display settings")}
        aria-expanded={open}
        aria-controls={panelId}
        onClick={() => setOpen((value) => !value)}
      >
        <Settings2 aria-hidden="true" />
      </button>
      {open && (
        <div className="editor-settings-panel" id={panelId} role="group" aria-label={t("Display settings")}>
          <span className="editor-settings-label">{t("Language and theme")}</span>
          <LanguageSwitcher />
        </div>
      )}
    </div>
  );
}
