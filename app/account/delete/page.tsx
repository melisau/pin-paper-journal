import { createClient } from "@/lib/supabase/server";
import { DeleteAccountForm } from "@/components/delete-account-form";

export const dynamic = "force-dynamic";
export const metadata = { title: "Delete your account · Pin & Paper" };

// Public on purpose: Google Play requires a web URL that explains account deletion.
export default async function DeleteAccountPage() {
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  return <DeleteAccountForm signedIn={Boolean(data?.claims)} />;
}
