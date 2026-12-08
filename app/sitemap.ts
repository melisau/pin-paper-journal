import type { MetadataRoute } from "next";
import { SITE_URL } from "@/lib/site";

const languages = { en: `${SITE_URL}/`, tr: `${SITE_URL}/tr` };

export default function sitemap(): MetadataRoute.Sitemap {
  return [
    { url: `${SITE_URL}/`, changeFrequency: "monthly", priority: 1, alternates: { languages } },
    { url: `${SITE_URL}/tr`, changeFrequency: "monthly", priority: 1, alternates: { languages } },
    { url: `${SITE_URL}/privacy`, changeFrequency: "yearly", priority: 0.3 },
  ];
}
