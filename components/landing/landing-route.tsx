import { redirect } from "next/navigation";
import AuthForm from "@/components/auth-form";
import LandingPage from "@/components/landing/landing-page";
import type { LandingLang } from "@/lib/landing-content";
import { createClient } from "@/lib/supabase/server";

type SearchParams = Record<string, string | string[] | undefined>;

/** Shared by `/` (English) and `/tr` (Turkish): sign-in issues, returning visitors, then the landing page. */
export default async function LandingRoute({ lang, searchParams }: { lang: LandingLang; searchParams: Promise<SearchParams> }) {
  const params = await searchParams;
  const auth = typeof params.auth === "string" ? params.auth : undefined;
  const error = typeof params.error === "string" ? params.error : undefined;
  // Redirects from protected routes and e-mail links land here with a reason:
  // those visitors need the sign-in form, not the introduction.
  if (auth || error) return <AuthForm authIssue={auth} callbackError={error} />;
  try {
    const { data } = await (await createClient()).auth.getClaims();
    // A returning visitor with a session goes straight on; the journal page
    // asks for the password again if the key is locked.
    if (typeof data?.claims?.sub === "string") redirect("/journal");
  } catch (caught) {
    if (caught && typeof caught === "object" && "digest" in caught) throw caught; // Next.js redirect
  }
  return <LandingPage lang={lang} playStoreUrl={process.env.NEXT_PUBLIC_PLAY_STORE_URL} />;
}
