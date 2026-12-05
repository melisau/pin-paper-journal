import { createClient } from "@/lib/supabase/server";
import { RecoveryCodeSettings } from "@/components/recovery-code-settings";

export const dynamic = "force-dynamic";
export const metadata = { title: "Recovery code · Pin & Paper" };

export default async function RecoveryCodePage() {
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  return <RecoveryCodeSettings signedIn={Boolean(data?.claims)} />;
}
