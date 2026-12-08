import type { MetadataRoute } from "next";
import { SITE_URL } from "@/lib/site";

export default function robots(): MetadataRoute.Robots {
  return {
    rules: { userAgent: "*", allow: ["/", "/tr", "/privacy"], disallow: ["/journal", "/account", "/auth", "/login", "/preview"] },
    sitemap: `${SITE_URL}/sitemap.xml`,
  };
}
