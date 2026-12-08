"use client";

import { Plus, Sparkles } from "lucide-react";
import { useLanguage } from "@/components/language-switcher";

/** Hero of the library. The loading screen renders this same component so the shelf never moves when the library arrives. */
export function LibraryHero({ showCreate, createDisabled, onCreate }: { showCreate: boolean; createDisabled: boolean; onCreate?: () => void }) {
  const { t } = useLanguage();
  return <section className="lib-hero" aria-labelledby="lib-title">
    <p className="lib-badge"><Sparkles aria-hidden="true"/>{t("Personal digital memory journal")}</p>
    <h1 id="lib-title">{t("Your little corner")}<br/>{t("of memories")}</h1>
    <p className="lib-lead">{t("Thoughts, photos and little joys — all in one place.")}</p>
    {showCreate && <button type="button" className="lib-primary" onClick={onCreate} disabled={createDisabled}><Plus aria-hidden="true"/>{t("Create new journal")}</button>}
  </section>;
}
