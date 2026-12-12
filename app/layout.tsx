import type { Metadata } from "next";
import { headers } from "next/headers";
import { Caveat, Cormorant_Garamond, DM_Sans, Inter, Manrope, Playfair_Display } from "next/font/google";
import { LANGUAGE_BOOTSTRAP } from "@/lib/i18n";
import { THEME_BOOTSTRAP } from "@/lib/theme";
import "./globals.css";
import "./themes.css";
import "./styles/components/index.css";

const cormorant = Cormorant_Garamond({ subsets: ["latin", "latin-ext"], weight: ["500", "600", "700"], style: ["normal", "italic"], variable: "--font-cormorant", display: "swap", preload: false });
const manrope = Manrope({ subsets: ["latin", "latin-ext"], variable: "--font-manrope", display: "swap", preload: false });
const caveat = Caveat({ subsets: ["latin", "latin-ext"], variable: "--font-caveat", display: "swap", preload: false });
const playfair = Playfair_Display({ subsets: ["latin", "latin-ext"], weight: ["500"], variable: "--font-playfair", display: "swap", preload: false });
const inter = Inter({ subsets: ["latin", "latin-ext"], weight: ["400", "500"], variable: "--font-inter", display: "swap", preload: false });
const dmSans = DM_Sans({ subsets: ["latin", "latin-ext"], weight: ["400"], variable: "--font-dm-sans", display: "swap", preload: false });

export const metadata: Metadata = {
  title: "Scraply",
  description: "A little home for your memories: a private, end-to-end encrypted journal for your thoughts, photographs, dreams and everyday moments.",
};

export default async function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const requestHeaders = await headers();
  const nonce = requestHeaders.get("x-nonce") ?? undefined;
  // The landing page is static per language (/ English, /tr Turkish), so it neither needs nor hides behind the language bootstrap.
  const path = requestHeaders.get("x-pathname");
  const landing = path === "/" || path === "/tr";
  return <html lang={path === "/tr" ? "tr" : "en"} suppressHydrationWarning className={`${cormorant.variable} ${manrope.variable} ${caveat.variable} ${playfair.variable} ${inter.variable} ${dmSans.variable}`}><head><script nonce={nonce} dangerouslySetInnerHTML={{ __html: THEME_BOOTSTRAP }}/>{!landing && <script nonce={nonce} dangerouslySetInnerHTML={{ __html: LANGUAGE_BOOTSTRAP }}/>}</head><body>{children}</body></html>;
}
