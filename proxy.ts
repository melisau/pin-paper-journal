import { NextRequest, NextResponse } from "next/server";
import { buildContentSecurityPolicy } from "@/lib/content-security-policy";

export function proxy(request: NextRequest) {
  // First-time visitors whose browser prefers Turkish land on /tr. Crawlers send no Accept-Language and links
  // from our own pages (Sec-Fetch-Site: same-origin) are never redirected, so both URLs stay indexable.
  if (request.nextUrl.pathname === "/" && request.method === "GET" && request.headers.get("sec-fetch-site") !== "same-origin") {
    const first = (request.headers.get("accept-language") ?? "").split(",")[0]?.trim().toLowerCase() ?? "";
    if (first === "tr" || first.startsWith("tr-")) {
      const target = request.nextUrl.clone();
      target.pathname = "/tr";
      const redirect = NextResponse.redirect(target, 307);
      redirect.headers.set("Vary", "Accept-Language, Sec-Fetch-Site");
      return redirect;
    }
  }
  const nonce = Buffer.from(crypto.randomUUID()).toString("base64");
  const policy = buildContentSecurityPolicy(
    nonce,
    process.env.NODE_ENV === "development",
    // WebKit (Safari) also upgrades http://127.0.0.1 to https, which breaks the local E2E server.
    // Only the E2E preview server sets this flag; production keeps the upgrade.
    process.env.NODE_ENV !== "development" && process.env.ENABLE_E2E_PREVIEW !== "1",
  );
  const requestHeaders = new Headers(request.headers);
  requestHeaders.set("x-nonce", nonce);
  // The root layout needs the path to give the Turkish landing page lang="tr" and to skip the language bootstrap there.
  requestHeaders.set("x-pathname", request.nextUrl.pathname);
  requestHeaders.set("Content-Security-Policy", policy);

  const response = NextResponse.next({ request: { headers: requestHeaders } });
  response.headers.set("Content-Security-Policy", policy);
  return response;
}

export const config = {
  matcher: [
    {
      source: "/((?!api|_next/static|_next/image|favicon.ico).*)",
      missing: [
        { type: "header", key: "next-router-prefetch" },
        { type: "header", key: "purpose", value: "prefetch" },
      ],
    },
  ],
};
