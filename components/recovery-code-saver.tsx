"use client";

import "@/app/styles/components/account.css";

import { useState } from "react";
import { Check, Copy, Download, KeyRound, Printer } from "lucide-react";
import { formatRecoveryCode, normalizeRecoveryCode } from "@/lib/crypto";
import { useLanguage } from "@/components/language-switcher";

export const RECOVERY_CODE_FILE_NAME = "pin-paper-recovery-code.txt";

export function recoveryCodeFileText(code: string, email?: string) {
  return [
    "Pin & Paper recovery code",
    email ? `Account: ${email}` : "",
    "",
    formatRecoveryCode(code),
    "",
    "This code is the only way to open your encrypted journals if you forget your password.",
    "Keep it somewhere safe and private (a password manager, or printed at home).",
    "Pin & Paper never stores it and cannot send it to you again.",
    "To use it: sign-in screen → Forgot password? → open the email link → Recovery code.",
    "",
  ].filter((line, index) => line || index !== 1).join("\n");
}

/**
 * The one moment the recovery code exists in readable form. Saving it is made hard
 * to skip: copy, download or print it, then confirm by ticking the box and typing
 * its last four characters.
 */
export function RecoveryCodeSaver({ code, email, onDone, continueLabel = "I saved it — continue" }: {
  code: string;
  email?: string;
  onDone: () => void;
  continueLabel?: string;
}) {
  const { t } = useLanguage();
  const [copied, setCopied] = useState(false);
  const [saved, setSaved] = useState(false);
  const [lastFour, setLastFour] = useState("");
  const raw = normalizeRecoveryCode(code);
  const lastFourMatches = lastFour.trim().length === 4 && lastFour.trim() === raw.slice(-4);
  const ready = saved && lastFourMatches;

  async function copy() {
    try {
      await navigator.clipboard.writeText(raw);
      setCopied(true);
    } catch {
      setCopied(false);
    }
  }

  function download() {
    const url = URL.createObjectURL(new Blob([recoveryCodeFileText(raw, email)], { type: "text/plain;charset=utf-8" }));
    const link = document.createElement("a");
    link.href = url;
    link.download = RECOVERY_CODE_FILE_NAME;
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  return <section className="recovery-saver" aria-labelledby="recovery-saver-title">
    <p className="recovery-saver-kicker"><KeyRound aria-hidden/> {t("Shown only once")}</p>
    <h2 id="recovery-saver-title">{t("Save your recovery code")}</h2>
    <p className="recovery-saver-copy">{t("If you forget your password, this code is the only way to open your journals. Pin & Paper never stores it and cannot show it again.")}</p>
    <code className="recovery-saver-code" data-testid="recovery-code" aria-label={t("Your recovery code")}>{formatRecoveryCode(raw)}</code>
    <div className="recovery-saver-actions">
      <button type="button" onClick={copy}>{copied ? <Check aria-hidden/> : <Copy aria-hidden/>} {t(copied ? "Copied" : "Copy code")}</button>
      <button type="button" onClick={download}><Download aria-hidden/> {t("Download .txt")}</button>
      <button type="button" onClick={() => window.print()}><Printer aria-hidden/> {t("Print")}</button>
    </div>
    <p className="recovery-saver-hint">{t("Good places: a password manager, or a printout kept at home. Avoid keeping it only on this device.")}</p>
    <label className="recovery-saver-check">
      <input type="checkbox" checked={saved} onChange={event => setSaved(event.target.checked)}/>
      <span>{t("I saved my recovery code somewhere safe outside this browser.")}</span>
    </label>
    <label className="recovery-saver-last">
      <span>{t("Type the last 4 characters of the code")}</span>
      <input value={lastFour} maxLength={4} autoComplete="off" spellCheck={false} onChange={event => setLastFour(event.target.value)} aria-invalid={lastFour.length === 4 && !lastFourMatches}/>
    </label>
    {lastFour.length === 4 && !lastFourMatches && <p className="recovery-saver-error" role="alert">{t("Those characters do not match the end of the code.")}</p>}
    <button type="button" className="auth-submit" disabled={!ready} onClick={onDone}>{t(continueLabel)}</button>
  </section>;
}
