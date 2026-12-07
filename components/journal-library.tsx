"use client";

import { showUserText } from "@/lib/default-content";
import { useEffect, useRef, useState } from "react";
import Image from "next/image";
import Link from "next/link";
import { BookHeart, Check, ChevronLeft, ChevronRight, CloudUpload, Download, LogOut, Palette, Pencil, Plus, Settings2, Sparkles, Trash2, Upload, X } from "lucide-react";
import type { Book, JournalCover } from "@/lib/journal-model";
import { coverBodyStyle, JOURNAL_COVERS, type CoverChoice } from "@/lib/journal-covers";
import { formatStorage, type StorageUsage } from "@/lib/storage-usage";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";
import { LibraryLoadingBooks } from "@/components/library-loading-books";
import type { PendingAssetDeletion } from "@/lib/journal-repository";
import { DialogSection } from "@/components/dialog-section";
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
  pendingAssetDeletions?: PendingAssetDeletion[]; retryingDeletion?: string | null; onRetryAssetDeletion?: (job: PendingAssetDeletion) => void;
};

export function JournalLibrary({ books, busy = false, message, onCreate, onDelete, onExport, onImport, onOpen, onRename, onToneChange, onCoverChange, localMigrationCount = 0, migrationBusy = false, migratedLocalCount = 0, onMigrateLocal, onRemoveMigratedLocal, onSignOut, storageUsage, pendingAssetDeletions = [], retryingDeletion = null, onRetryAssetDeletion }: Props) {
  const { language, t } = useLanguage();
  const [editingId, setEditingId] = useState<string | null>(null);
  const [paletteId, setPaletteId] = useState<string | null>(null);
  const [appearanceTab, setAppearanceTab] = useState<"covers" | "colours">("covers");
  const [libraryEditing, setLibraryEditing] = useState(false);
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
  const openCreate = () => { setNewTitle(""); setNewTone("kraft"); setNewCover(DEFAULT_NEW_COVER); setNewTab("covers"); setCreateOpen(true); };
  const submitCreate = () => { setCreateOpen(false); onCreate({ title: newTitle.trim() || "Untitled Journal", tone: newTone, cover: newCover }); };
  const shelfRef = useRef<HTMLDivElement>(null);
  const shelfDragRef = useRef<{ pointerId: number; startX: number; startScrollLeft: number; moved: boolean } | null>(null);
  const suppressShelfClickRef = useRef(false);
  const [shelfScroll, setShelfScroll] = useState({ left: false, right: false });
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
  }, [books.length, libraryEditing]);
  const scrollShelf = (direction: -1 | 1) => {
    const shelf = shelfRef.current;
    if (shelf) shelf.scrollBy({ left: direction * Math.max(230, shelf.clientWidth * 0.7), behavior: "smooth" });
  };
  const startShelfDrag = (event: React.PointerEvent<HTMLDivElement>) => {
    const shelf = event.currentTarget;
    suppressShelfClickRef.current = false;
    if (event.pointerType !== "mouse" || event.button !== 0 || window.innerWidth <= 650 || shelf.scrollWidth <= shelf.clientWidth + 1) return;
    if ((event.target as HTMLElement).closest(".book-actions, input")) return;
    shelfDragRef.current = { pointerId: event.pointerId, startX: event.clientX, startScrollLeft: shelf.scrollLeft, moved: false };
  };
  const moveShelfDrag = (event: React.PointerEvent<HTMLDivElement>) => {
    const drag = shelfDragRef.current;
    if (!drag || drag.pointerId !== event.pointerId) return;
    const distance = event.clientX - drag.startX;
    if (!drag.moved && Math.abs(distance) < 6) return;
    if (!drag.moved) {
      drag.moved = true;
      suppressShelfClickRef.current = true;
      event.currentTarget.classList.add("is-dragging");
      event.currentTarget.setPointerCapture(event.pointerId);
    }
    event.preventDefault();
    event.currentTarget.scrollLeft = drag.startScrollLeft - distance;
  };
  const stopShelfDrag = (event: React.PointerEvent<HTMLDivElement>) => {
    if (shelfDragRef.current?.pointerId !== event.pointerId) return;
    shelfDragRef.current = null;
    if (event.type === "pointercancel") suppressShelfClickRef.current = false;
    event.currentTarget.classList.remove("is-dragging");
    if (event.currentTarget.hasPointerCapture(event.pointerId)) event.currentTarget.releasePointerCapture(event.pointerId);
  };
  const beginRename = (book: Book) => { setEditingId(book.id); setPaletteId(null); setDraft(book.title); };
  const finishRename = () => { if (editingId && draft.trim()) onRename(editingId, draft.trim()); setEditingId(null); };
  const toggleLibraryEditing = () => { setLibraryEditing(current => !current); setEditingId(null); setPaletteId(null); };
  const selectedBook = books.find(book => book.id === paletteId);

  return <main className={`library-screen ${libraryEditing ? "editing-library" : ""}`}>
    <div className="library-copy"><LanguageSwitcher/><span className="eyebrow">SCRAPLY</span><h1>{t("Your little corner")}<br/>{t("of memories")}</h1><p>{t("Thoughts, photos and little joys — all in one place.")}</p>
      <div className="backup-actions"><button onClick={onExport} aria-label={t("Export backup")}><Download/><span className="backup-action-text"><span>{language === "tr" ? "Yedeği" : "Export"}</span><span>{language === "tr" ? "dışa aktar" : "backup"}</span></span></button><label aria-label={t("Import backup")}><Upload/><span className="backup-action-text"><span>{language === "tr" ? "Yedeği" : "Import"}</span><span>{language === "tr" ? "içe aktar" : "backup"}</span></span><input type="file" accept="application/json,.json" onChange={event => { const file=event.target.files?.[0]; if(file)onImport(file); event.target.value=""; }}/></label>{books.length > 0 && <button className={libraryEditing ? "active" : ""} onClick={toggleLibraryEditing} aria-label={t(libraryEditing ? "Done" : "Edit library")}>{libraryEditing ? <Check/> : <Settings2/>}<span className="backup-action-text">{libraryEditing ? t("Done") : <><span>{language === "tr" ? "Kütüphaneyi" : "Edit"}</span><span>{language === "tr" ? "düzenle" : "library"}</span></>}</span></button>}{onSignOut&&<button onClick={onSignOut} disabled={busy}><LogOut/> {t("Sign out")}</button>}</div>
    </div>
    {storageUsage && <section className="storage-usage" aria-label={t("Encrypted photo storage usage")}>
      <div><strong>{t("Encrypted storage")}</strong><span>{formatStorage(storageUsage.usedBytes)} {t("of")} {formatStorage(storageUsage.quotaBytes)}</span></div>
      <progress value={storageUsage.usedBytes} max={storageUsage.quotaBytes}/>
    </section>}
    {onSignOut && <p className="library-account-links"><button type="button" onClick={() => setRecoveryPanelOpen(true)}>{t("Recovery code")}</button> · <Link href="/account/delete">{t("Delete your account")}</Link> · <Link href="/privacy">{t("Privacy policy")}</Link></p>}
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
    <div className="shelf-scene" aria-busy={busy}><div className="shelf-track">
      {shelfScroll.left && <button className="shelf-scroll-button shelf-scroll-left" onClick={() => scrollShelf(-1)} aria-label={t("Scroll journals left")}><ChevronLeft/></button>}
      <div className={`books-row ${shelfScroll.left || shelfScroll.right ? "draggable-shelf" : ""}`} ref={shelfRef} onPointerDown={startShelfDrag} onPointerMove={moveShelfDrag} onPointerUp={stopShelfDrag} onPointerCancel={stopShelfDrag} onClickCapture={event => { if (!suppressShelfClickRef.current) return; event.preventDefault(); event.stopPropagation(); suppressShelfClickRef.current = false; }} onDragStart={event => event.preventDefault()}>
      {books.length === 0 ? busy ? <LibraryLoadingBooks label={t("Preparing your journals")}/> : <section className="empty-library" role="status">
        <span className="empty-book"><BookHeart/></span><span className="empty-sparkle">✦</span>
        <p className="empty-kicker">{t("YOUR STORY STARTS HERE")}</p>
        <h2>{t("A blank shelf, ready for you")}</h2>
        <p>{t("Make a private little home for thoughts, photographs and everyday magic.")}</p>
        <button onClick={openCreate}><Plus/> {t("Create my first journal")}</button>
      </section> : <>
        {books.map((book, index) => <article key={book.id} className="book-card">
          <button className={`book-cover ${book.tone} ${book.cover ? "preset-cover" : ""} ${book.cover && JOURNAL_COVERS.find(choice => choice.id === book.cover)?.body ? "normalized-cover" : ""}`} style={{ "--tilt": `${index % 2 ? 2 : -2}deg` } as React.CSSProperties} onClick={() => onOpen(book.id)} aria-label={`${t("Open")} ${showUserText(t, book.title)}`}>
            {book.cover && <CoverArtwork cover={JOURNAL_COVERS.find(choice => choice.id === book.cover) ?? JOURNAL_COVERS[0]} className="book-cover-art" sizes="(max-width: 650px) 170px, 190px"/>}
            <span className="book-band">{showUserText(t, book.label)}</span><i>✦</i><strong>{showUserText(t, book.title)}</strong><small>2026</small>
          </button>
          {libraryEditing && <div className="book-actions">
            {editingId === book.id ? <>
              <input autoFocus value={draft} maxLength={60} aria-label={t("Journal name")} onChange={event => setDraft(event.target.value)} onKeyDown={event => { if (event.key === "Enter") finishRename(); if (event.key === "Escape") setEditingId(null); }}/>
              <button onClick={finishRename} aria-label={t("Save journal name")}><Check/></button><button onClick={() => setEditingId(null)} aria-label={t("Cancel rename")}><X/></button>
            </> : <><button onClick={() => beginRename(book)} aria-label={`${t("Rename")} ${t(book.title)}`}><Pencil/></button><button className="appearance-action" onClick={() => { setPaletteId(paletteId === book.id ? null : book.id); setAppearanceTab("covers"); }} aria-label={`${t("Choose journal appearance for")} ${t(book.title)}`} aria-expanded={paletteId === book.id}><Palette/><span>{t("Appearance")}</span></button><button onClick={() => onDelete(book)} aria-label={`${t("Delete")} ${t(book.title)}`}><Trash2/></button></>}
          </div>}
        </article>)}
        <button className="new-journal-card" onClick={openCreate} aria-label={t("New journal")} disabled={busy}><span className="new-journal-icon"><Plus/></span><strong>{t(busy ? "Please wait…" : "New journal")}</strong><span className="new-journal-caption">{t("make it yours")}</span></button>
      </>}
      </div>
      {shelfScroll.right && <button className="shelf-scroll-button shelf-scroll-right" onClick={() => scrollShelf(1)} aria-label={t("Scroll journals right")}><ChevronRight/></button>}
    </div><div className="wood-shelf"/></div><p className="library-hint">{t("Choose a journal to begin")}</p>
    {createOpen && <div className="appearance-backdrop" onClick={() => setCreateOpen(false)}>
      <DialogSection className="appearance-picker new-journal-dialog" onClose={() => setCreateOpen(false)} aria-label={t("Set up your journal")} onClick={event => event.stopPropagation()}>
        <form onSubmit={event => { event.preventDefault(); submitCreate(); }}>
        <div className="appearance-picker-heading"><div><span className="eyebrow">SCRAPLY</span><h2>{t("Set up your journal")}</h2><p>{t("Choose how it looks and give it a name. You can change both later.")}</p></div><button type="button" className="appearance-close" onClick={() => setCreateOpen(false)} aria-label={t("Close")}><X/></button></div>
        <label className="new-journal-name" style={{ display: "grid", gap: 6, margin: "12px 0" }}><span>{t("Journal name")}</span><input style={{ minHeight: 44, padding: "0 14px", borderRadius: 12, border: "1px solid #cdbfb1", font: "inherit" }} autoFocus value={newTitle} maxLength={60} placeholder={t("Untitled Journal")} onChange={event => setNewTitle(event.target.value)}/></label>
        <div className="appearance-tabs" role="tablist" aria-label={t("Appearance type")}>{(["covers", "colours"] as const).map(tab => <button type="button" key={tab} role="tab" aria-selected={newTab === tab} onClick={() => setNewTab(tab)}>{tab === "covers" ? t("Ready-made journals") : t("Cover colours")}</button>)}</div>
        {newTab === "covers" ? <div className="appearance-covers">
          {JOURNAL_COVERS.map(cover => <button type="button" key={cover.id} className={`appearance-cover-option ${newCover === cover.id ? "selected" : ""}`} onClick={() => setNewCover(cover.id)} aria-label={t(cover.label)} aria-pressed={newCover === cover.id}><span className="appearance-cover-frame"><span className="appearance-cover-body"><CoverArtwork cover={cover} className="appearance-cover-art" sizes="(max-width: 500px) 95px, 88px"/></span></span><span>{t(cover.label)}</span>{newCover === cover.id && <Check className="appearance-check"/>}</button>)}
        </div> : <div className="appearance-colours">{BOOK_TONES.map(tone => <button type="button" key={tone.id} className={`appearance-colour-option ${tone.id} ${newTone === tone.id && !newCover ? "selected" : ""}`} onClick={() => { setNewTone(tone.id); setNewCover(undefined); }} aria-label={t(tone.label)} aria-pressed={newTone === tone.id && !newCover}><span>{newTone === tone.id && !newCover && <Check/>}</span>{t(tone.label)}</button>)}</div>}
        <div className="new-journal-actions" style={{ display: "flex", justifyContent: "flex-end", gap: 10, marginTop: 16 }}><button type="button" className="appearance-remove-cover" onClick={() => setCreateOpen(false)}>{t("Cancel")}</button><button type="submit" className="appearance-remove-cover" style={{ background: "#c9788a", color: "#fff" }} disabled={busy}>{t("Create journal")}</button></div>
        </form>
      </DialogSection>
    </div>}
    {libraryEditing && selectedBook && <div className="appearance-backdrop" onClick={() => setPaletteId(null)}>
      <DialogSection className="appearance-picker" onClose={() => setPaletteId(null)} aria-label={`${t("Choose journal appearance for")} ${t(selectedBook.title)}`} onClick={event => event.stopPropagation()}>
        <div className="appearance-picker-heading"><div><span className="eyebrow">SCRAPLY</span><h2>{t("Choose journal appearance")}</h2><p>{t("Change only the cover; your pages stay as they are.")}</p></div><button className="appearance-close" onClick={() => setPaletteId(null)} aria-label={t("Close")}><X/></button></div>
        <div className="appearance-tabs" role="tablist" aria-label={t("Appearance type")}>{(["covers", "colours"] as const).map(tab => <button key={tab} role="tab" aria-selected={appearanceTab === tab} onClick={() => setAppearanceTab(tab)}>{tab === "covers" ? t("Ready-made journals") : t("Cover colours")}</button>)}</div>
        {appearanceTab === "covers" ? <div className="appearance-covers">
          {JOURNAL_COVERS.map(cover => <button key={cover.id} className={`appearance-cover-option ${selectedBook.cover === cover.id ? "selected" : ""}`} onClick={() => { onCoverChange(selectedBook.id, cover.id); setPaletteId(null); }} aria-label={t(cover.label)} aria-pressed={selectedBook.cover === cover.id}><span className="appearance-cover-frame"><span className="appearance-cover-body"><CoverArtwork cover={cover} className="appearance-cover-art" sizes="(max-width: 500px) 95px, 88px"/></span></span><span>{t(cover.label)}</span>{selectedBook.cover === cover.id && <Check className="appearance-check"/>}</button>)}
          {selectedBook.cover && <button className="appearance-remove-cover" onClick={() => { onCoverChange(selectedBook.id, undefined); setPaletteId(null); }}>{t("Use a plain colour cover")}</button>}
        </div> : <div className="appearance-colours">{BOOK_TONES.map(tone => <button key={tone.id} className={`appearance-colour-option ${tone.id} ${selectedBook.tone === tone.id && !selectedBook.cover ? "selected" : ""}`} onClick={() => { onToneChange(selectedBook.id, tone.id); setPaletteId(null); }} aria-label={t(tone.label)}><span>{selectedBook.tone === tone.id && !selectedBook.cover && <Check/>}</span>{t(tone.label)}</button>)}</div>}
      </DialogSection>
    </div>}
  </main>;
}
