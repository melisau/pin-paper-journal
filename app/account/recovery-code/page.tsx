import { redirect } from "next/navigation";

export const dynamic = "force-dynamic";

/**
 * Settings → Recovery code is a dialog in the journal library (it shares that page's
 * bundle). This address stays for links and bookmarks.
 */
export default function RecoveryCodePage() {
  redirect("/journal?recovery-code");
}
