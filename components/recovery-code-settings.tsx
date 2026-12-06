"use client";

import "@/app/styles/components/account.css";

import Image from "next/image";
import Link from "next/link";
import { FormEvent, useState } from "react";
import { useRouter } from "next/navigation";
import { KeyRound, LockKeyhole } from "lucide-react";
import { createClient } from "@/lib/supabase/client";
import { confirmRecoveryCodeSaved, RecoveryError, rotateRecoveryCode } from "@/lib/recovery-repository";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";
import { RecoveryCodeSaver } from "@/components/recovery-code-saver";
import { DialogSection } from "@/components/dialog-section";

/**
 * Settings → Recovery code. The old code cannot be shown (it is never stored), so the
 * page issues a new one after the password is checked. The old code stops working.
 */
export function RecoveryCodeSettings({ signedIn, onClose }: { signedIn: boolean; onClose?: () => void }) {
  const router = useRouter();
  const { t } = useLanguage();
  const [password, setPassword] = useState("");
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState<{ code: string; userId: string; email?: string } | null>(null);

  async function submit(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setMessage("");
    try {
      const { userId, recoveryCode } = await rotateRecoveryCode(password);
      const { data } = await createClient().auth.getUser();
      setResult({ code: recoveryCode, userId, email: data?.user?.email ?? undefined });
      setPassword("");
    } catch (error) {
      if (error instanceof RecoveryError && error.code === "wrong-password") setMessage("That password is not correct.");
      else if (error instanceof RecoveryError && error.code === "key-mismatch") setMessage("Your account password is valid, but it no longer opens the journal encryption key. Use your recovery code to reconnect it.");
      else if (error instanceof RecoveryError && error.code === "session") setMessage("We couldn't verify your sign-in with the journal server. Please sign in again.");
      else setMessage("A new recovery code could not be created. Check your connection and try again.");
    } finally {
      setBusy(false);
    }
  }

  const finish = (userId: string) => { confirmRecoveryCodeSaved(userId); if (onClose) onClose(); else router.replace("/journal"); };

  const content = <>
      {!onClose && <LanguageSwitcher/>}
      <div className="auth-mark"><Image src="/brand/pin-paper-icon.png" alt="" width={24} height={24} /><span>SCRAPLY</span></div>
      <p className="auth-kicker">{t("Account")}</p>
      {result ? <>
        <p className="auth-copy" role="status">{t("Your new recovery code is ready. The old code no longer works.")}</p>
        <RecoveryCodeSaver code={result.code} email={result.email} continueLabel="I saved it — back to my journals" onDone={() => finish(result.userId)}/>
      </> : <>
        <h1>{t("Recovery code")}</h1>
        <p className="auth-copy">{t("Your recovery code is never stored, so it cannot be shown again. You can create a new one at any time: the old code stops working, and your journals stay as they are.")}</p>
        {signedIn ? <form onSubmit={submit}>
          <label><span><LockKeyhole/> {t("Password")}</span><input type="password" autoComplete="current-password" required value={password} onChange={event => setPassword(event.target.value)} /></label>
          <button className="auth-submit" disabled={busy || !password}><KeyRound aria-hidden/> {t(busy ? "Creating…" : "Create a new recovery code")}</button>
        </form> : <>
          <p className="auth-copy">{t("Sign in first so we know the account is yours, then come back to this page.")}</p>
          <Link className="auth-submit delete-account-home" href="/login">{t("Sign in")}</Link>
        </>}
        {message && <p className="auth-message" role="status">{t(message)}</p>}
        <p className="auth-security">{onClose ? <button type="button" className="auth-link" onClick={onClose}>{t("Cancel")}</button> : <Link href="/journal">{t("Back to my journals")}</Link>}</p>
      </>}
  </>;

  // Inside the library (Settings → Recovery code) it opens as a dialog over the shelf.
  if (onClose) return <div className="recovery-panel-backdrop" onClick={event => { if (event.target === event.currentTarget && !result) onClose(); }}>
    <DialogSection className="auth-paper recovery-page recovery-panel" onClose={result ? undefined : onClose} aria-label={t("Recovery code")}>{content}</DialogSection>
  </div>;
  return <main className="auth-screen"><section className="auth-paper recovery-page">{content}</section></main>;
}
