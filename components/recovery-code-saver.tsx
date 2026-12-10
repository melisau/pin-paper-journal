"use client";

import "@/app/styles/components/account.css";

import { useState } from "react";
import { Check, Copy, Download, KeyRound, Printer } from "lucide-react";
import { formatRecoveryCode, normalizeRecoveryCode } from "@/lib/crypto";
import { useLanguage } from "@/components/language-switcher";

export const RECOVERY_CODE_FILE_NAME = "scraply-recovery-code.txt";

export function recoveryCodeFileText(code: string, email?: string) {
  return [
    "Scraply recovery code",
    email ? `Account: ${email}` : "",
    "",
    formatRecoveryCode(code),
    "",
    "This code is the only way to open your encrypted journals if you forget your password.",
    "Keep it somewhere safe and private (a password manager, or printed at home).",
    "Scraply never stores it and cannot send it to you again.",
    "To use it: sign-in screen → Forgot password? → open the email link → Recovery code.",
    "",
  ].filter((line, index) => line || index !== 1).join("\n");
}

/**
 * The one moment the recovery code exists in readable form. Kept light: one save
 * action (copy, download or print) enables "I saved it". Where `onLater` is given
 * (first sign-in), the person can skip for now; the library then reminds them and
 * they create a fresh code with their password when they are ready.
 */
export function RecoveryCodeSaver({ code, email, onDone, onLater, continueLabel = "I saved it — continue" }: {
  code: string;
  email?: string;
  onDone: () => void;
  onLater?: () => void;
  continueLabel?: string;
}) {
  const { t } = useLanguage();
  const [copied, setCopied] = useState(false);
  const [kept, setKept] = useState(false);
  const raw = normalizeRecoveryCode(code);

  async function copy() {
    try {
      await navigator.clipboard.writeText(raw);
      setCopied(true);
      setKept(true);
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
    setKept(true);
  }

  function print() {
    window.print();
    setKept(true);
  }

  return <section className="recovery-saver" aria-labelledby="recovery-saver-title">
    <p className="recovery-saver-kicker"><KeyRound aria-hidden/> {t("Your spare key")}</p>
    <h2 id="recovery-saver-title">{t("Save your recovery code")}</h2>
    <p className="recovery-saver-copy">{t("Your journals are encrypted so only you can read them. If you ever forget your password, this code lets you back in. Save it once and you are done.")}</p>
    <code className="recovery-saver-code" data-testid="recovery-code" aria-label={t("Your recovery code")}>{formatRecoveryCode(raw)}</code>
    <div className="recovery-saver-actions">
      <button type="button" onClick={download}><Download aria-hidden/> {t("Download .txt")}</button>
      <button type="button" onClick={copy}>{copied ? <Check aria-hidden/> : <Copy aria-hidden/>} {t(copied ? "Copied" : "Copy code")}</button>
      <button type="button" onClick={print}><Printer aria-hidden/> {t("Print")}</button>
    </div>
    <p className="recovery-saver-hint">{t("A password manager or a downloaded file is enough.")}</p>
    <button type="button" className="auth-submit" disabled={!kept} onClick={onDone}>{t(continueLabel)}</button>
    {onLater && <button type="button" className="auth-link" onClick={onLater}>{t("Remind me later")}</button>}
  </section>;
}
