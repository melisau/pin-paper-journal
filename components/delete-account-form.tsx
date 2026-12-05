"use client";

import "@/app/styles/components/account.css";

import Image from "next/image";
import Link from "next/link";
import { FormEvent, useState } from "react";
import { useRouter } from "next/navigation";
import { LockKeyhole, Trash2 } from "lucide-react";
import { AccountDeletionError, deleteOwnAccount } from "@/lib/account-repository";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";

export function DeleteAccountForm({ signedIn }: { signedIn: boolean }) {
  const router = useRouter();
  const { t } = useLanguage();
  const [password, setPassword] = useState("");
  const [confirmed, setConfirmed] = useState(false);
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (!confirmed) return setMessage("Tick the box to confirm that you understand this cannot be undone.");
    setBusy(true);
    setMessage("Deleting your journals and account…");
    try {
      await deleteOwnAccount(password);
      setDone(true);
      setMessage("");
      router.refresh();
    } catch (error) {
      if (error instanceof AccountDeletionError && error.code === "wrong-password") setMessage("That password is not correct.");
      else if (error instanceof AccountDeletionError && error.code === "cleanup") setMessage("Some photos could not be removed yet. Nothing else was lost; please try again in a moment.");
      else setMessage("Your account could not be deleted. Check your connection and try again.");
    } finally {
      setBusy(false);
    }
  }

  return <main className="auth-screen">
    <section className="auth-paper delete-account-page">
      <LanguageSwitcher/>
      <div className="auth-mark"><Image src="/brand/pin-paper-icon.png" alt="" width={24} height={24} /><span>PIN & PAPER</span></div>
      <p className="auth-kicker">{t("Account")}</p>
      <h1>{t("Delete your account")}</h1>
      {done ? <>
        <p className="auth-copy" role="status">{t("Your account and all of its journals were permanently deleted.")}</p>
        <Link className="auth-submit delete-account-home" href="/">{t("Back to home")}</Link>
      </> : <>
        <p className="auth-copy">{t("This permanently deletes your account, every journal, every page and every photo stored in Pin & Paper. It cannot be undone and we cannot recover it for you.")}</p>
        <ul className="delete-account-list">
          <li>{t("Journals, pages, stickers and encrypted photos are removed from our servers.")}</li>
          <li>{t("Your email address and sign-in are removed.")}</li>
          <li>{t("Backups you exported yourself stay on your device; they are yours.")}</li>
        </ul>
        {signedIn ? <form onSubmit={submit}>
          <label><span><LockKeyhole/> {t("Password")}</span><input type="password" autoComplete="current-password" required value={password} onChange={event => setPassword(event.target.value)} /></label>
          <label className="security-mode"><input type="checkbox" checked={confirmed} onChange={event => setConfirmed(event.target.checked)} /><span>{t("I understand that this permanently deletes everything and cannot be undone.")}</span></label>
          <button className="auth-submit delete-account-submit" disabled={busy || !password}><Trash2/> {t(busy ? "Deleting…" : "Delete my account permanently")}</button>
        </form> : <>
          <p className="auth-copy">{t("Sign in first so we know the account is yours, then come back to this page.")}</p>
          <Link className="auth-submit delete-account-home" href="/login">{t("Sign in")}</Link>
        </>}
        {message && <p className="auth-message" role="status">{t(message)}</p>}
        <p className="auth-security"><Link href="/privacy">{t("Privacy policy")}</Link></p>
      </>}
    </section>
  </main>;
}
