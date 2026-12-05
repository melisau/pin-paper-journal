"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { KeyRound } from "lucide-react";
import { hasUnconfirmedRecoveryCode } from "@/lib/recovery-reminder";
import { useLanguage } from "@/components/language-switcher";

/** Library notice while a recovery code was shown but its saving never confirmed. */
export function RecoveryReminder() {
  const { t } = useLanguage();
  const [visible, setVisible] = useState(false);
  useEffect(() => { queueMicrotask(() => setVisible(hasUnconfirmedRecoveryCode())); }, []);
  if (!visible) return null;
  return <section className="migration-card recovery-reminder" role="note">
    <span><KeyRound aria-hidden/></span>
    <div><strong>{t("Save a recovery code")}</strong><p>{t("You have not confirmed saving your recovery code. Without it, a forgotten password means losing your journals. Create a new one and keep it safe.")}</p></div>
    <Link className="recovery-reminder-action" href="/account/recovery-code">{t("Create recovery code")}</Link>
  </section>;
}
