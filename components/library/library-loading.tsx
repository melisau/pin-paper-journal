"use client";

import { BrandMark } from "@/components/brand-mark";
import { LibraryHero } from "@/components/library/library-hero";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";
import { ChevronDown, UserRound } from "lucide-react";

/** Shown while /journal loads: same nav, hero and shelf frame as the library, so nothing jumps when the data arrives. */
export function LibraryLoading() {
  const { t } = useLanguage();
  return <main className="lib" aria-busy="true">
    <header className="lib-nav">
      <span className="lib-brand"><BrandMark/><span>Scraply</span></span>
      <div className="lib-nav-tools">
        <LanguageSwitcher/>
        <span className="lib-menu lib-account"><span className="lib-pill"><UserRound aria-hidden="true"/><span>{t("My account")}</span><ChevronDown aria-hidden="true"/></span></span>
      </div>
    </header>
    <LibraryHero showCreate createDisabled/>
    <section className="lib-shelf-section" role="status" aria-label={t("Preparing journals")}>
      <div className="lib-toolbar"><h2 aria-hidden="true">&nbsp;</h2></div>
      <div className="lib-shelf"><ul className="lib-books">
        {[0, 1, 2, 3].map(i => <li key={i} className="lib-book lib-skeleton" aria-hidden="true"><span className="lib-cover"/><span className="lib-label"/><span className="lib-meta"/></li>)}
      </ul></div>
    </section>
  </main>;
}
