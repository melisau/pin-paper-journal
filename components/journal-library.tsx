"use client";

import { showUserText } from "@/lib/default-content";
import { useEffect, useRef, useState } from "react";
import Image from "next/image";
import Link from "next/link";
import { Check, ChevronLeft, ChevronRight, Cloud, CloudUpload, Download, FolderLock, KeyRound, LogOut, MoreHorizontal, Palette, Pencil, Plus, Search, ShieldCheck, Sparkles, Trash2, Upload, UserRound, X, ChevronDown, ArrowUpDown } from "lucide-react";
import type { Book, JournalCover } from "@/lib/journal-model";
import { coverBodyStyle, JOURNAL_COVERS, type CoverChoice } from "@/lib/journal-covers";
import { formatStorage, type StorageUsage } from "@/lib/storage-usage";
import type { JournalStat } from "@/lib/journal-stats";
import { formatPageCount, formatUpdated, sortBooks, type LibrarySort } from "@/lib/library-format";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";
import type { PendingAssetDeletion } from "@/lib/journal-repository";
import { DialogSection } from "@/components/dialog-section";
import { MenuButton, type MenuItem } from "@/components/library/menu-button";
import { RecoveryReminder } from "@/components/recovery-reminder";
import { RecoveryCodeSettings } from "@/components/recovery-code-settings";

export type { Book } from "@/lib/journal-model";
export type NewJournalOptions = { title: string; tone: string; cover?: JournalCover };

/** Ice-blue cover every new journal starts with (same on mobile). */
const DEFAULT_NEW_COVER: JournalCover = "journal-11";

const BOOK_TONES = [
  { id: "rose", label: "Blush rose" }, { id: "sage", label: "Soft sage" },
  { id: "blue", label: "Powder blue" }, { id: "butter", label: "Warm butter" },
  { id: "lilac", label: "Dusty lilac" }, { id: "kraft", label: "Craft paper" },
];

/** Quick-start cover colours on the "new journal" card (spec: espresso, rose, sage, beige). */
const QUICK_COVERS = [
  { id: "espresso", tone: "kraft", label: "Espresso", cover: "journal-9" as JournalCover },
  { id: "rose", tone: "rose", label: "Rose", cover: undefined },
  { id: "sage", tone: "sage", label: "Sage", cover: undefined },
  { id: "beige", tone: "kraft", label: "Beige", cover: undefined },
] as const;

function CoverArtwork({ cover, className, sizes }: { cover: CoverChoice; className: string; sizes: string }) {
  const source = `/covers/${cover.id}.png`;
  if (!cover.body) return <Image className={className} src={source} alt="" draggable={false} fill sizes={sizes}/>;
  return <Image className={className} src={source} alt="" draggable={false} width={cover.body.imageWidth} height={cover.body.imageHeight} sizes={sizes} style={coverBodyStyle(cover.body)}/>;
}

type Props = {
  books: Book[]; busy?: boolean; message?: string; onCreate: (options: NewJournalOptions) => void; onDelete: (book: Book) => void;
  onExport: () => void; onImport: (file: File) => void; onOpen: (id: string) => void;
  onRename: (id: string, title: string) => void; onToneChange: (id: string, tone: string) => void;
  onCoverChange: (id: string, cover?: JournalCover) => void;
  localMigrationCount?: number; migrationBusy?: boolean; migratedLocalCount?: number; onMigrateLocal?: (backupPassword: string) => void; onRemoveMigratedLocal?: () => void;
  onSignOut?: () => void;
  storageUsage?: StorageUsage | null;
  journalStats?: Record<string, JournalStat>;
  loadError?: string; onRetryLoad?: () => void;
  pendingAssetDeletions?: PendingAssetDeletion[]; retryingDeletion?: string | null; onRetryAssetDeletion?: (job: PendingAssetDeletion) => void;
};

export function JournalLibrary({ books, busy = false, message, onCreate, onDelete, onExport, onImport, onOpen, onRename, onToneChange, onCoverChange, localMigrationCount = 0, migrationBusy = false, migratedLocalCount = 0, onMigrateLocal, onRemoveMigratedLocal, onSignOut, storageUsage, journalStats = {}, loadError = "", onRetryLoad, pendingAssetDeletions = [], retryingDeletion = null, onRetryAssetDeletion }: Props) {
  const { language, t } = useLanguage();
  const [renamingId, setRenamingId] = useState<string | null>(null);
  const [paletteId, setPaletteId] = useState<string | null>(null);
  const [appearanceTab, setAppearanceTab] = useState<"covers" | "colours">("covers");
  const [recoveryPanelOpen, setRecoveryPanelOpen] = useState(false);
  // /account/recovery-code sends people here with ?recovery-code to open the dialog.
  useEffect(() => { if (new URLSearchParams(location.search).has("recovery-code")) queueMicrotask(() => setRecoveryPanelOpen(true)); }, []);
  const [migrationPasswordOpen, setMigrationPasswordOpen] = useState(false);
  const [migrationPassword, setMigrationPassword] = useState("");
  const [migrationPasswordConfirmation, setMigrationPasswordConfirmation] = useState("");
  const [migrationPasswordError, setMigrationPasswordError] = useState("");
  const [draft, setDraft] = useState("");
  const [createOpen, setCreateOpen] = useState(false);
  const [newTitle, setNewTitle] = useState("");
  const [newTone, setNewTone] = useState("kraft");
  const [newCover, setNewCover] = useState<JournalCover | undefined>(DEFAULT_NEW_COVER);
  const [newTab, setNewTab] = useState<"covers" | "colours">("covers");
  const [query, setQuery] = useState("");
  const [sort, setSort] = useState<LibrarySort>("updated");
  const importInput = useRef<HTMLInputElement>(null);
  const shelfRef = useRef<HTMLDivElement>(null);
  const [shelfScroll, setShelfScroll] = useState({ left: false, right: false });
  const storageRef = useRef<HTMLElement>(null);
  const openCreate = (preset?: { tone: string; cover?: JournalCover }) => { setNewTitle(""); setNewTone(preset?.tone ?? "kraft"); setNewCover(preset ? preset.cover : DEFAULT_NEW_COVER); setNewTab(preset && !preset.cover ? "colours" : "covers"); setCreateOpen(true); };
  const submitCreate = () => { setCreateOpen(false); onCreate({ title: newTitle.trim() || "Untitled Journal", tone: newTone, cover: newCover }); };
  const beginRename = (book: Book) => { setRenamingId(book.id); setDraft(book.title); };
  const finishRename = () => { if (renamingId && draft.trim()) onRename(renamingId, draft.trim()); setRenamingId(null); };
  const selectedBook = books.find(book => book.id === paletteId);
  const renamingBook = books.find(book => book.id === renamingId);
  const needle = query.trim().toLocaleLowerCase(language);
  const visible = sortBooks(books, sort, journalStats, language).filter(book => !needle || showUserText(t, book.title).toLocaleLowerCase(language).includes(needle));
  const searching = needle.length > 0;
  const percent = storageUsage && storageUsage.quotaBytes > 0 ? Math.min(100, Math.round(storageUsage.usedBytes / storageUsage.quotaBytes * 100)) : 0;

  useEffect(() => {
    const shelf = shelfRef.current;
    if (!shelf) return;
    const update = () => {
      const next = { left: shelf.scrollLeft > 2, right: shelf.scrollLeft + shelf.clientWidth < shelf.scrollWidth - 2 };
      setShelfScroll(current => current.left === next.left && current.right === next.right ? current : next);
    };
    update();
    const observer = typeof ResizeObserver === "undefined" ? null : new ResizeObserver(update);
    observer?.observe(shelf);
    shelf.addEventListener("scroll", update, { passive: true });
    window.addEventListener("resize", update);
    return () => { observer?.disconnect(); shelf.removeEventListener("scroll", update); window.removeEventListener("resize", update); };
  }, [books.length, query, sort, loadError]);
  const scrollShelf = (direction: -1 | 1) => shelfRef.current?.scrollBy({ left: direction * Math.max(230, shelfRef.current.clientWidth * 0.7), behavior: "smooth" });

  const accountItems: MenuItem[] = [
    { key: "import", label: t("Import backup"), icon: <Upload/>, onSelect: () => importInput.current?.click() },
    { key: "export", label: t("Export backup"), icon: <Download/>, onSelect: onExport },
    ...(storageUsage ? [{ key: "storage", label: t("Encrypted storage"), icon: <FolderLock/>, onSelect: () => { storageRef.current?.scrollIntoView({ behavior: "smooth", block: "center" }); storageRef.current?.focus(); } }] : []),
    ...(onSignOut ? [{ key: "recovery", label: t("Recovery code"), icon: <KeyRound/>, onSelect: () => setRecoveryPanelOpen(true), separatorBefore: true }] : []),
    { key: "privacy", label: t("Privacy & security"), icon: <ShieldCheck/>, href: "/privacy", separatorBefore: !onSignOut },
    ...(onSignOut ? [
      { key: "delete", label: t("Delete your account"), icon: <Trash2/>, href: "/account/delete" },
      { key: "signout", label: t("Sign out"), icon: <LogOut/>, onSelect: onSignOut, separatorBefore: true },
    ] : []),
  ];

  const bookItems = (book: Book): MenuItem[] => [
    { key: "rename", label: t("Rename"), icon: <Pencil/>, onSelect: () => beginRename(book) },
    { key: "appearance", label: t("Change cover and colour"), icon: <Palette/>, onSelect: () => { setPaletteId(book.id); setAppearanceTab("covers"); } },
    { key: "delete", label: t("Delete"), icon: <Trash2/>, danger: true, separatorBefore: true, onSelect: () => onDelete(book) },
  ];

  const meta = (book: Book) => {
    const stat = journalStats[book.id];
    if (!stat) return "";
    return `${formatPageCount(language, stat.pageCount)} · ${formatUpdated(language, stat.updatedAt)}`;
  };

  return <main className="lib" aria-busy={busy}>
    <header className="lib-nav">
      <Link className="lib-brand" href="/journal" aria-label="Scraply">Scraply</Link>
      <nav className="lib-tabs" aria-label={t("Main")}><span className="lib-tab" aria-current="page">{t("My journals")}</span></nav>
      <div className="lib-nav-tools">
        <LanguageSwitcher/>
        <MenuButton label={t("My account")} className="lib-account" triggerClassName="lib-pill" trigger={<><UserRound aria-hidden="true"/><span>{t("My account")}</span><ChevronDown aria-hidden="true"/></>} items={accountItems}/>
        <input ref={importInput} type="file" accept="application/json,.json" hidden aria-label={t("Import backup")} onChange={event => { const file = event.target.files?.[0]; if (file) onImport(file); event.target.value = ""; }}/>
      </div>
    </header>

    <section className="lib-hero" aria-labelledby="lib-title">
      <p className="lib-badge"><Sparkles aria-hidden="true"/>{t("Personal digital memory journal")}</p>
      <h1 id="lib-title">{t("Your little corner")}<br/>{t("of memories")}</h1>
      <p className="lib-lead">{t("Thoughts, photos and little joys — all in one place.")}</p>
      {(books.length > 0 || busy || loadError) && <button type="button" className="lib-primary" onClick={() => openCreate()} disabled={busy || Boolean(loadError)}><Plus aria-hidden="true"/>{t("Create new journal")}</button>}
    </section>

    {onSignOut && <RecoveryReminder key={String(recoveryPanelOpen)} onCreate={() => setRecoveryPanelOpen(true)}/>}
    {onSignOut && recoveryPanelOpen && <RecoveryCodeSettings signedIn onClose={() => { setRecoveryPanelOpen(false); history.replaceState(null, "", location.pathname); }}/>}
    {localMigrationCount > 0 && <section className="migration-card">
      <span><CloudUpload/></span><div><strong>{t("Bring your local journals with you")}</strong><p>{language === "tr" ? `${localMigrationCount} defter şifrelenip özel bulut rafına taşınmaya hazır. Önce parola korumalı bir yedek indirilir; yerel kopyalar korunur.` : `${localMigrationCount} ${localMigrationCount === 1 ? "journal is" : "journals are"} ready to encrypt and move to your private cloud shelf. A password-protected backup downloads first, and the local copies stay untouched.`}</p></div>
      {!migrationPasswordOpen ? <button onClick={() => setMigrationPasswordOpen(true)} disabled={migrationBusy}>{t("Back up & move to cloud")}</button> : <form className="migration-password-form" onSubmit={event => {event.preventDefault();if(migrationPassword.length<10){setMigrationPasswordError(t("Use at least 10 characters for the backup password."));return}if(migrationPassword!==migrationPasswordConfirmation){setMigrationPasswordError(t("The backup passwords do not match."));return}setMigrationPasswordError("");onMigrateLocal?.(migrationPassword);setMigrationPassword("");setMigrationPasswordConfirmation("")}}>
        <label>{t("Backup password")}<input type="password" autoComplete="new-password" minLength={10} required value={migrationPassword} onChange={event=>setMigrationPassword(event.target.value)}/></label>
        <label>{t("Confirm backup password")}<input type="password" autoComplete="new-password" minLength={10} required value={migrationPasswordConfirmation} onChange={event=>setMigrationPasswordConfirmation(event.target.value)}/></label>
        <small>{t("You will need this password to restore the downloaded backup.")}</small>
        {migrationPasswordError&&<small role="alert">{migrationPasswordError}</small>}
        <div><button type="submit" disabled={migrationBusy}>{t(migrationBusy?"Encrypting & moving…":"Encrypt backup & move")}</button><button type="button" onClick={()=>{setMigrationPasswordOpen(false);setMigrationPassword("");setMigrationPasswordConfirmation("");setMigrationPasswordError("")}} disabled={migrationBusy}>{t("Cancel")}</button></div>
      </form>}
    </section>}
    {migratedLocalCount > 0 && <section className="migration-card">
      <span><Check/></span><div><strong>{t("Your cloud copies are ready")}</strong><p>{language === "tr" ? `Orijinal ${migratedLocalCount} yerel defter hâlâ bu cihazda. Yalnızca ek kopyaya ihtiyacın yoksa kaldır.` : `The original local ${migratedLocalCount === 1 ? "journal is" : "journals are"} still on this device. Remove them only if you no longer need the extra local copy.`}</p></div>
      <button onClick={onRemoveMigratedLocal}>{t(migratedLocalCount === 1 ? "Remove local copy" : "Remove local copies")}</button>
    </section>}
    {message && <p className="library-notice" role="status"><Sparkles/>{t(message)}</p>}
    {pendingAssetDeletions.length > 0 && <section className="migration-card pending-cleanup-card"><span><CloudUpload/></span><div><strong>{t("Encrypted files are waiting for cleanup")}</strong><p>{t("A deleted journal still has encrypted files in storage. Retry cleanup to release that space.")}</p>{pendingAssetDeletions.map(job => <div key={job.id} className="pending-cleanup-job"><span>{t("Deleted journal")} · {job.storage_paths.length} {t("files")}</span><button type="button" onClick={() => onRetryAssetDeletion?.(job)} disabled={retryingDeletion === job.id || busy}>{retryingDeletion === job.id ? t("Retrying…") : t("Retry cleanup")}</button></div>)}</div></section>}
    {loadError ? <section className="lib-state lib-error" role="alert">
      <h2>{t("Your journals could not be loaded")}</h2>
      <p>{t("Check your connection and try again.")}</p>
      {onRetryLoad && <button type="button" className="lib-outline" onClick={onRetryLoad}>{t("Try again")}</button>}
    </section> : books.length === 0 && !busy ? <section className="lib-state lib-empty" role="status">
      <Sparkles aria-hidden="true"/>
      <h2>{t("Ready to write your first moment?")}</h2>
      <p>{t("Make a private little home for thoughts, photographs and everyday magic.")}</p>
      <button type="button" className="lib-primary" onClick={() => openCreate()}><Plus aria-hidden="true"/>{t("Create your first journal")}</button>
    </section> : <section className="lib-shelf-section" aria-labelledby="lib-shelf-title">
      <div className="lib-toolbar">
        <h2 id="lib-shelf-title">{t("Your journals")} · {books.length}</h2>
        <div className="lib-toolbar-tools">
          <label className="lib-search"><Search aria-hidden="true"/><input type="search" value={query} onChange={event => setQuery(event.target.value)} placeholder={t("Search journals")} aria-label={t("Search journals")}/></label>
          <label className="lib-sort"><ArrowUpDown aria-hidden="true"/><select value={sort} onChange={event => setSort(event.target.value as LibrarySort)} aria-label={t("Sort journals")}>
            <option value="updated">{t("Last updated")}</option><option value="created">{t("Date created")}</option><option value="alphabetical">{t("Alphabetical")}</option>
          </select><ChevronDown aria-hidden="true"/></label>
        </div>
      </div>
      {searching && visible.length === 0 ? <div className="lib-state lib-no-results" role="status">
        <p>{t("No results found for “{query}”", { query: query.trim() })}</p>
        <button type="button" className="lib-link" onClick={() => setQuery("")}>{t("Clear search")}</button>
      </div> : <div className="lib-track">
        {shelfScroll.left && <button type="button" className="lib-scroll lib-scroll-left" onClick={() => scrollShelf(-1)} aria-label={t("Scroll journals left")}><ChevronLeft aria-hidden="true"/></button>}
        {shelfScroll.right && <button type="button" className="lib-scroll lib-scroll-right" onClick={() => scrollShelf(1)} aria-label={t("Scroll journals right")}><ChevronRight aria-hidden="true"/></button>}
        <div className="lib-shelf" ref={shelfRef}>
        <ul className="lib-books" aria-label={t("Your journals")}>
          {busy && books.length === 0 ? [0, 1, 2, 3].map(i => <li key={i} className="lib-book lib-skeleton" aria-hidden="true"><span className="lib-cover"/><span className="lib-label"/><span className="lib-meta"/></li>) : visible.map(book => {
            const choice = book.cover ? JOURNAL_COVERS.find(item => item.id === book.cover) ?? JOURNAL_COVERS[0] : undefined;
            return <li key={book.id} className="lib-book">
              <button type="button" className={`lib-cover ${choice ? "has-art" : `tone-${book.tone}`}`} onClick={() => onOpen(book.id)} aria-label={`${t("Open")} ${showUserText(t, book.title)}`}>
                {choice && <CoverArtwork cover={choice} className="book-cover-art" sizes="(max-width: 650px) 150px, 190px"/>}
              </button>
              <MenuButton label={`${t("Journal options")}: ${showUserText(t, book.title)}`} className="lib-card-menu" triggerClassName="lib-dots" trigger={<MoreHorizontal aria-hidden="true"/>} items={bookItems(book)}/>
              <span className="lib-label">{showUserText(t, book.title)}</span>
              <span className="lib-meta">{meta(book)}</span>
            </li>;
          })}
          {!searching && !(busy && books.length === 0) && <li className="lib-book lib-new">
            <div className="lib-new-card">
              <button type="button" className="lib-new-main" onClick={() => openCreate()} aria-label={t("New journal")} disabled={busy}><Plus aria-hidden="true"/><strong>{t(busy ? "Please wait…" : "New journal")}</strong></button>
              <div className="lib-swatches" role="group" aria-label={t("Pick a cover colour")}>
                {QUICK_COVERS.map(swatch => <button key={swatch.id} type="button" className={`lib-swatch swatch-${swatch.id}`} aria-label={`${t("Start with")} ${t(swatch.label)}`} onClick={() => openCreate({ tone: swatch.tone, cover: swatch.cover })} disabled={busy}/>)}
              </div>
            </div>
          </li>}
        </ul>
        </div>
      </div>}
    </section>}

    <footer className="lib-footer">
      {storageUsage && <section className="lib-storage" ref={storageRef} tabIndex={-1} aria-label={t("Encrypted photo storage usage")}>
        <div className="lib-storage-row">
          <span><strong>{t("Secure encrypted storage")}:</strong> {formatStorage(storageUsage.usedBytes)} / {formatStorage(storageUsage.quotaBytes)} · %{percent}</span>
          {onSignOut && <span className="lib-synced"><Cloud aria-hidden="true"/>{t("Synced with the cloud")}</span>}
        </div>
        <progress value={storageUsage.usedBytes} max={storageUsage.quotaBytes} aria-label={t("Encrypted storage")}/>
      </section>}
      <p className="lib-legal"><Link href="/privacy">{t("Privacy policy")}</Link></p>
    </footer>
    {createOpen && <div className="appearance-backdrop" onClick={() => setCreateOpen(false)}>
      <DialogSection className="appearance-picker new-journal-dialog" onClose={() => setCreateOpen(false)} aria-label={t("Set up your journal")} onClick={event => event.stopPropagation()}>
        <form onSubmit={event => { event.preventDefault(); submitCreate(); }}>
        <div className="appearance-picker-heading"><div><span className="eyebrow">SCRAPLY</span><h2>{t("Set up your journal")}</h2><p>{t("Choose how it looks and give it a name. You can change both later.")}</p></div><button type="button" className="appearance-close" onClick={() => setCreateOpen(false)} aria-label={t("Close")}><X/></button></div>
        <label className="new-journal-name" style={{ display: "grid", gap: 6, margin: "12px 0" }}><span>{t("Journal name")}</span><input style={{ minHeight: 44, padding: "0 14px", borderRadius: 12, border: "1px solid #cdbfb1", font: "inherit" }} autoFocus value={newTitle} maxLength={60} placeholder={t("Untitled Journal")} onChange={event => setNewTitle(event.target.value)}/></label>
        <div className="appearance-tabs" role="tablist" aria-label={t("Appearance type")}>{(["covers", "colours"] as const).map(tab => <button type="button" key={tab} role="tab" aria-selected={newTab === tab} onClick={() => setNewTab(tab)}>{tab === "covers" ? t("Ready-made journals") : t("Cover colours")}</button>)}</div>
        {newTab === "covers" ? <div className="appearance-covers">
          {JOURNAL_COVERS.map(cover => <button type="button" key={cover.id} className={`appearance-cover-option ${newCover === cover.id ? "selected" : ""}`} onClick={() => setNewCover(cover.id)} aria-label={t(cover.label)} aria-pressed={newCover === cover.id}><span className="appearance-cover-frame"><span className="appearance-cover-body"><CoverArtwork cover={cover} className="appearance-cover-art" sizes="(max-width: 500px) 95px, 88px"/></span></span><span>{t(cover.label)}</span>{newCover === cover.id && <Check className="appearance-check"/>}</button>)}
        </div> : <div className="appearance-colours">{BOOK_TONES.map(tone => <button type="button" key={tone.id} className={`appearance-colour-option ${tone.id} ${newTone === tone.id && !newCover ? "selected" : ""}`} onClick={() => { setNewTone(tone.id); setNewCover(undefined); }} aria-label={t(tone.label)} aria-pressed={newTone === tone.id && !newCover}><span>{newTone === tone.id && !newCover && <Check/>}</span>{t(tone.label)}</button>)}</div>}
        <div className="new-journal-actions"><button type="button" className="new-journal-cancel" onClick={() => setCreateOpen(false)}>{t("Cancel")}</button><button type="submit" className="new-journal-submit" disabled={busy}>{t("Create journal")}</button></div>
        </form>
      </DialogSection>
    </div>}
    {selectedBook && <div className="appearance-backdrop" onClick={() => setPaletteId(null)}>
      <DialogSection className="appearance-picker" onClose={() => setPaletteId(null)} aria-label={`${t("Choose journal appearance for")} ${t(selectedBook.title)}`} onClick={event => event.stopPropagation()}>
        <div className="appearance-picker-heading"><div><span className="eyebrow">SCRAPLY</span><h2>{t("Choose journal appearance")}</h2><p>{t("Change only the cover; your pages stay as they are.")}</p></div><button className="appearance-close" onClick={() => setPaletteId(null)} aria-label={t("Close")}><X/></button></div>
        <div className="appearance-tabs" role="tablist" aria-label={t("Appearance type")}>{(["covers", "colours"] as const).map(tab => <button key={tab} role="tab" aria-selected={appearanceTab === tab} onClick={() => setAppearanceTab(tab)}>{tab === "covers" ? t("Ready-made journals") : t("Cover colours")}</button>)}</div>
        {appearanceTab === "covers" ? <div className="appearance-covers">
          {JOURNAL_COVERS.map(cover => <button key={cover.id} className={`appearance-cover-option ${selectedBook.cover === cover.id ? "selected" : ""}`} onClick={() => { onCoverChange(selectedBook.id, cover.id); setPaletteId(null); }} aria-label={t(cover.label)} aria-pressed={selectedBook.cover === cover.id}><span className="appearance-cover-frame"><span className="appearance-cover-body"><CoverArtwork cover={cover} className="appearance-cover-art" sizes="(max-width: 500px) 95px, 88px"/></span></span><span>{t(cover.label)}</span>{selectedBook.cover === cover.id && <Check className="appearance-check"/>}</button>)}
          {selectedBook.cover && <button className="appearance-remove-cover" onClick={() => { onCoverChange(selectedBook.id, undefined); setPaletteId(null); }}>{t("Use a plain colour cover")}</button>}
        </div> : <div className="appearance-colours">{BOOK_TONES.map(tone => <button key={tone.id} className={`appearance-colour-option ${tone.id} ${selectedBook.tone === tone.id && !selectedBook.cover ? "selected" : ""}`} onClick={() => { onToneChange(selectedBook.id, tone.id); setPaletteId(null); }} aria-label={t(tone.label)}><span>{selectedBook.tone === tone.id && !selectedBook.cover && <Check/>}</span>{t(tone.label)}</button>)}</div>}
      </DialogSection>
    </div>}
    {renamingBook && <div className="appearance-backdrop" onClick={() => setRenamingId(null)}>
      <DialogSection className="appearance-picker lib-rename" onClose={() => setRenamingId(null)} aria-label={t("Rename")} onClick={event => event.stopPropagation()}>
        <form onSubmit={event => { event.preventDefault(); finishRename(); }}>
          <div className="appearance-picker-heading"><div><h2>{t("Rename")}</h2></div><button type="button" className="appearance-close" onClick={() => setRenamingId(null)} aria-label={t("Close")}><X/></button></div>
          <label className="new-journal-name" style={{ display: "grid", gap: 6, margin: "12px 0" }}><span>{t("Journal name")}</span><input autoFocus value={draft} maxLength={60} onChange={event => setDraft(event.target.value)}/></label>
          <div className="new-journal-actions"><button type="button" className="new-journal-cancel" onClick={() => setRenamingId(null)}>{t("Cancel")}</button><button type="submit" className="new-journal-submit">{t("Save journal name")}</button></div>
        </form>
      </DialogSection>
    </div>}

  </main>;
}
