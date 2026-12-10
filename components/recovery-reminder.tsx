"use client";

import { useEffect, useState } from "react";
import { KeyRound } from "lucide-react";
import { hasUnconfirmedRecoveryCode } from "@/lib/recovery-reminder";
import { useLanguage } from "@/components/language-switcher";

/** Library notice while a recovery code was shown but its saving never confirmed. */
export function RecoveryReminder({ onCreate }: { onCreate: () => void }) {
  const { t } = useLanguage();
  const [visible, setVisible] = useState(false);
  useEffect(() => { queueMicrotask(() => setVisible(hasUnconfirmedRecoveryCode())); }, []);
  if (!visible) return null;
  return <section className="migration-card recovery-reminder" role="note">
    <span><KeyRound aria-hidden/></span>
    <div><strong>{t("Save a recovery code")}</strong><p>{t("It takes a minute and lets you back into your journals if you ever forget your password.")}</p></div>
    <button type="button" className="recovery-reminder-action" onClick={onCreate}>{t("Create recovery code")}</button>
  </section>;
}
