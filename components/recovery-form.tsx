"use client";

import "@/app/styles/components/account.css";

import Image from "next/image";
import { FormEvent, useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { AlertTriangle, KeyRound, LockKeyhole, MonitorSmartphone, Trash2 } from "lucide-react";
import { rewrapAccountKeyWithRecovery, type WrappedKey } from "@/lib/crypto";
import { getAccountMasterKey, isHighSecurityMode, restoreAccountMasterKey, setAccountMasterKey } from "@/lib/key-vault";
import { createClient } from "@/lib/supabase/client";
import { confirmRecoveryCodeSaved, RecoveryError, resetPasswordWithDeviceKey, startFreshVault } from "@/lib/recovery-repository";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";
import { RecoveryCodeSaver } from "@/components/recovery-code-saver";

type Mode = "code" | "device" | "reset";

/** The word typed to confirm the reset, in the person's language. */
export const RESET_CONFIRM_WORD = { en: "DELETE", tr: "SİL" } as const;

function recoveryErrorMessage(error: unknown) {
  if (error instanceof RecoveryError) {
    if (error.code === "session") return "Your recovery session expired. Request a new password-reset email.";
    if (error.code === "key-mismatch") return "The key saved in this browser does not open this account's journals. Use your recovery code instead.";
    if (error.code === "cleanup") return "Some photos could not be removed yet. Nothing else was lost; please try again in a moment.";
  }
  return "Recovery could not be completed. Check your connection and try again.";
}

export function RecoveryForm() {
  const router = useRouter();
  const { t, language } = useLanguage();
  const [mode, setMode] = useState<Mode>("code");
  const [deviceKeyAvailable, setDeviceKeyAvailable] = useState(false);
  const [recoveryCode, setRecoveryCode] = useState("");
  const [password, setPassword] = useState("");
  const [confirmation, setConfirmation] = useState("");
  const [resetWord, setResetWord] = useState("");
  const [resetUnderstood, setResetUnderstood] = useState(false);
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);
  const [newCode, setNewCode] = useState<{ code: string; userId: string; email?: string } | null>(null);
  const confirmWord = RESET_CONFIRM_WORD[language];

  // A browser that was unlocked before (and not in high-security mode) may still hold
  // the master key. Then the new password can be set without the recovery code.
  useEffect(() => {
    let cancelled = false;
    void (async () => {
      const { data } = await createClient().auth.getUser();
      const userId = data?.user?.id;
      if (!userId || cancelled) return;
      if (await restoreAccountMasterKey(userId) && !cancelled) {
        setDeviceKeyAvailable(true);
        setMode(current => current === "code" ? "device" : current);
      }
    })().catch(() => undefined);
    return () => { cancelled = true; };
  }, []);

  function switchMode(next: Mode) {
    setMode(next);
    setMessage("");
  }

  async function recoverWithCode(userId: string) {
    const supabase = createClient();
    const { data: bundle, error: bundleError } = await supabase
      .from("user_key_bundles")
      .select("wrapped_by_recovery")
      .eq("user_id", userId)
      .single();
    if (bundleError || !bundle) throw new Error(bundleError?.message || "Your encryption recovery bundle could not be found.");

    const recovered = await rewrapAccountKeyWithRecovery(bundle.wrapped_by_recovery as WrappedKey, recoveryCode, password);
    const { error: passwordError } = await supabase.auth.updateUser({ password });
    if (passwordError) throw new Error(passwordError.message);
    const { error: wrapError } = await supabase
      .from("user_key_bundles")
      .update({ wrapped_by_password: recovered.wrappedByPassword, updated_at: new Date().toISOString() })
      .eq("user_id", userId);
    if (wrapError) throw new Error(`Your password changed, but the encryption key could not be updated: ${wrapError.message}. Retry with the same new password and recovery code.`);

    await setAccountMasterKey(recovered.masterKey, userId, !isHighSecurityMode());
    setMessage("Password updated. Opening your encrypted journals…");
    router.replace("/journal");
  }

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (password !== confirmation) return setMessage("The new passwords do not match.");
    if (password.length < 10) return setMessage("Use at least 10 characters for your new password.");
    if (mode === "reset" && (!resetUnderstood || resetWord.trim().toLocaleUpperCase(language === "tr" ? "tr-TR" : "en-US") !== confirmWord)) {
      return setMessage("To start over, tick the box and type the confirmation word.");
    }
    setBusy(true);
    try {
      if (mode === "code") {
        setMessage("Opening your encryption key with the recovery code…");
        const supabase = createClient();
        const { data: userData, error: userError } = await supabase.auth.getUser();
        if (userError || !userData.user) throw new Error("Your recovery session expired. Request a new password-reset email.");
        await recoverWithCode(userData.user.id);
        return;
      }
      const { data } = await createClient().auth.getUser();
      const email = data?.user?.email ?? undefined;
      if (mode === "device") {
        setMessage("Securing your journals…");
        const result = await resetPasswordWithDeviceKey(getAccountMasterKey(), password);
        setNewCode({ code: result.recoveryCode, userId: result.userId, email });
      } else {
        setMessage("Deleting the old journals and creating a new encrypted vault…");
        const result = await startFreshVault(password);
        setNewCode({ code: result.recoveryCode, userId: result.userId, email });
      }
      setMessage("");
    } catch (error) {
      if (mode !== "code") return setMessage(recoveryErrorMessage(error));
      const text = error instanceof Error ? error.message : "Recovery could not be completed.";
      setMessage(text.includes("operation-specific") || text.includes("decrypt") ? "The recovery code is not valid. Check every character and try again." : text);
    } finally {
      setBusy(false);
    }
  }

  if (newCode) {
    return <main className="auth-screen">
      <section className="auth-paper recovery-page">
        <LanguageSwitcher/>
        <div className="auth-mark"><Image src="/brand/pin-paper-icon.png" alt="" width={24} height={24} /><span>PIN & PAPER</span></div>
        <p className="auth-copy" role="status">{t(mode === "reset" ? "Your new password is set and your account has a new, empty encrypted vault." : "Your new password is set. Your journals are unlocked.")}</p>
        <RecoveryCodeSaver code={newCode.code} email={newCode.email} onDone={() => { confirmRecoveryCodeSaved(newCode.userId); router.replace("/journal"); }}/>
      </section>
    </main>;
  }

  const resetReady = resetUnderstood && resetWord.trim().toLocaleUpperCase(language === "tr" ? "tr-TR" : "en-US") === confirmWord;

  return <main className="auth-screen">
    <section className="auth-paper recovery-page">
      <LanguageSwitcher/>
      <div className="auth-mark"><Image src="/brand/pin-paper-icon.png" alt="" width={24} height={24} /><span>PIN & PAPER</span></div>
      <p className="auth-kicker">{t("Recover your private journal")}</p>
      <h1>{t(mode === "reset" ? "Start over without the code" : "Choose a new password")}</h1>

      {mode === "device" && <div className="recovery-callout recovery-callout-good" role="note">
        <MonitorSmartphone aria-hidden/>
        <p>{t("Good news: this browser still holds your journal key. You can choose a new password without the recovery code, and you will get a new recovery code.")}</p>
      </div>}

      {mode === "code" && <>
        <p className="auth-copy">{t("Your recovery code opens the existing encryption key. Your journal content never needs to be sent as readable text.")}</p>
        <details className="recovery-help" open>
          <summary>{t("Where is my recovery code?")}</summary>
          <p>{t("It was shown once, on the “Save your recovery code” screen right after your first sign-in (on the web or in the app). It is a long code of letters and numbers.")}</p>
          <p>{t("Look in your password manager, notes, screenshots, a downloaded pin-paper-recovery-code.txt file, or a printout.")}</p>
          <p>{t("Pin & Paper never stores it, so we cannot look it up or email it to you.")}</p>
        </details>
      </>}

      {mode === "reset" && <div className="recovery-callout recovery-callout-danger" role="alert">
        <AlertTriangle aria-hidden/>
        <div>
          <p><strong>{t("Without the recovery code, your current journals cannot be opened by anyone, including us.")}</strong></p>
          <p>{t("You can keep this account and start again: this permanently deletes every journal, page and photo in it, sets your new password and gives you a new recovery code.")}</p>
          <p>{t("Still signed in on another browser? Open this reset link there instead: if that browser holds your journal key, you can keep your journals.")}</p>
        </div>
      </div>}

      <form onSubmit={submit}>
        {mode === "code" && <label><span><KeyRound/> {t("Recovery code")}</span><input type="password" autoComplete="one-time-code" spellCheck={false} required value={recoveryCode} onChange={event => setRecoveryCode(event.target.value)} /></label>}
        <label><span><LockKeyhole/> {t("New password")}</span><input type="password" minLength={10} autoComplete="new-password" required value={password} onChange={event => setPassword(event.target.value)} /></label>
        <label><span><LockKeyhole/> {t("Confirm new password")}</span><input type="password" minLength={10} autoComplete="new-password" required value={confirmation} onChange={event => setConfirmation(event.target.value)} /></label>
        {mode === "reset" && <>
          <label className="security-mode"><input type="checkbox" checked={resetUnderstood} onChange={event => setResetUnderstood(event.target.checked)}/><span>{t("I understand that my current journals and photos will be permanently deleted and cannot be recovered.")}</span></label>
          <label><span>{t("Type {word} to confirm", { word: confirmWord })}</span><input autoComplete="off" spellCheck={false} value={resetWord} onChange={event => setResetWord(event.target.value)} /></label>
        </>}
        {mode === "reset"
          ? <button className="auth-submit recovery-reset-submit" disabled={busy || !resetReady}><Trash2 aria-hidden/> {t(busy ? "Starting over…" : "Delete everything and start over")}</button>
          : <button className="auth-submit" disabled={busy}>{t(busy ? "Securing your journals…" : mode === "device" ? "Set new password" : "Update password & unlock")}</button>}
      </form>
      {message && <p className="auth-message" role="status">{t(message)}</p>}

      <div className="recovery-mode-links">
        {mode !== "code" && <button type="button" className="auth-link" onClick={() => switchMode("code")}>{t("I have my recovery code")}</button>}
        {mode === "code" && deviceKeyAvailable && <button type="button" className="auth-link" onClick={() => switchMode("device")}>{t("Use the key saved in this browser")}</button>}
        {mode !== "reset" && <button type="button" className="auth-link recovery-lost-link" onClick={() => switchMode("reset")}>{t("I don't have my recovery code")}</button>}
      </div>
      <p className="auth-security"><LockKeyhole/> {t("Your recovery code is never stored by Pin & Paper.")}</p>
    </section>
  </main>;
}
