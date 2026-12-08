import type { Metadata } from "next";
import { LANDING, type LandingLang } from "@/lib/landing-content";
import { SITE_URL } from "@/lib/site";

const OG_IMAGE = "/og/scraply-og.png";

export function landingMetadata(lang: LandingLang): Metadata {
  const copy = LANDING[lang];
  return {
    metadataBase: new URL(SITE_URL),
    title: { absolute: copy.meta.title },
    description: copy.meta.description,
    alternates: {
      canonical: copy.path,
      languages: { en: "/", tr: "/tr", "x-default": "/" },
    },
    openGraph: {
      type: "website", siteName: "Scraply", url: copy.path, title: copy.meta.title, description: copy.meta.description,
      locale: lang === "tr" ? "tr_TR" : "en_US", alternateLocale: lang === "tr" ? ["en_US"] : ["tr_TR"],
      images: [{ url: OG_IMAGE, width: 1200, height: 630, alt: copy.meta.ogAlt }],
    },
    twitter: { card: "summary_large_image", title: copy.meta.title, description: copy.meta.description, images: [{ url: OG_IMAGE, alt: copy.meta.ogAlt }] },
  };
}
