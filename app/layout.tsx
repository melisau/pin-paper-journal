import type { Metadata } from "next";
import { headers } from "next/headers";
import { Caveat, Cormorant_Garamond, Manrope } from "next/font/google";
import { LANGUAGE_BOOTSTRAP } from "@/lib/i18n";
import { THEME_BOOTSTRAP } from "@/lib/theme";
import "./globals.css";
import "./themes.css";
import "./styles/components/index.css";

const cormorant = Cormorant_Garamond({ subsets: ["latin", "latin-ext"], weight: ["500", "600", "700"], style: ["normal", "italic"], variable: "--font-cormorant", display: "swap", preload: false });
const manrope = Manrope({ subsets: ["latin", "latin-ext"], variable: "--font-manrope", display: "swap", preload: false });
const caveat = Caveat({ subsets: ["latin", "latin-ext"], variable: "--font-caveat", display: "swap", preload: false });

export const metadata: Metadata = {
  title: "Scraply",
  description: "A private, encrypted digital journal for memories, photos and little joys.",
};

export default async function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const nonce = (await headers()).get("x-nonce") ?? undefined;
  return <html lang="en" suppressHydrationWarning className={`${cormorant.variable} ${manrope.variable} ${caveat.variable}`}><head><script nonce={nonce} dangerouslySetInnerHTML={{ __html: THEME_BOOTSTRAP }}/><script nonce={nonce} dangerouslySetInnerHTML={{ __html: LANGUAGE_BOOTSTRAP }}/></head><body>{children}</body></html>;
}
