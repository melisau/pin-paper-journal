import { render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import LandingPage from "@/components/landing/landing-page";
import AuthForm from "@/components/auth-form";
import { LANDING } from "@/lib/landing-content";
import { landingMetadata } from "@/lib/landing-metadata";

const mocks = vi.hoisted(() => ({
  claims: vi.fn(),
  redirect: vi.fn((to: string) => { throw Object.assign(new Error("NEXT_REDIRECT"), { digest: `NEXT_REDIRECT;${to}` }); }),
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ replace: vi.fn(), push: vi.fn() }), redirect: mocks.redirect }));
vi.mock("@/lib/supabase/server", () => ({ createClient: async () => ({ auth: { getClaims: mocks.claims } }) }));
vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({ auth: { getSession: async () => ({ data: { session: null }, error: null }) } }) }));
vi.mock("@/lib/key-vault", () => ({
  isHighSecurityMode: () => false, restoreAccountMasterKey: vi.fn(), setAccountMasterKey: vi.fn(), setHighSecurityMode: vi.fn(),
}));

beforeEach(() => { localStorage.clear(); vi.clearAllMocks(); });

describe("landing page", () => {
  it("has one h1, section headings, and links to sign up and sign in", () => {
    render(<LandingPage />);
    expect(screen.getAllByRole("heading", { level: 1 })).toHaveLength(1);
    expect(screen.getByRole("heading", { level: 1 })).toHaveTextContent("Your memories deserve a little home.");
    expect(screen.getAllByRole("heading", { level: 2 }).length).toBeGreaterThanOrEqual(5);
    for (const link of screen.getAllByRole("link", { name: "Start for free" })) expect(link).toHaveAttribute("href", "/login?mode=signup");
    expect(screen.getByRole("link", { name: "Sign in" })).toHaveAttribute("href", "/login");
    expect(screen.getAllByRole("img").length).toBeGreaterThanOrEqual(3);
    for (const img of screen.getAllByRole("img")) expect(img).toHaveAttribute("alt", expect.stringMatching(/\S/));
  });

  it("renders the Turkish copy on /tr without any client dictionary", () => {
    render(<LandingPage lang="tr" />);
    expect(screen.getByRole("heading", { level: 1 })).toHaveTextContent("Anıların küçük bir yuvayı hak ediyor.");
    expect(screen.getAllByRole("link", { name: "Ücretsiz başla" }).length).toBeGreaterThan(1);
    expect(screen.getByRole("link", { name: "Giriş yap" })).toBeInTheDocument();
    expect(screen.getByText("Verilerimi kim okuyabilir?")).toBeInTheDocument();
  });

  it("has no language or theme switcher and links the other language from the footer", () => {
    render(<LandingPage lang="tr"/>);
    expect(screen.queryByRole("group", { name: /dil|language/i })).toBeNull();
    expect(screen.queryByRole("button", { name: /tema|theme|dark|karanlık/i })).toBeNull();
    expect(screen.getByRole("link", { name: "English" })).toHaveAttribute("href", "/");
  });

  it("embeds SoftwareApplication, Organization and FAQPage JSON-LD", () => {
    const { container } = render(<LandingPage />);
    const data = JSON.parse(container.querySelector('script[type="application/ld+json"]')!.textContent!);
    expect(data.map((d: { "@type": string }) => d["@type"]).sort()).toEqual(["FAQPage", "Organization", "SoftwareApplication"]);
    expect(data.find((d: { "@type": string }) => d["@type"] === "FAQPage").mainEntity).toHaveLength(LANDING.en.faq.items.length);
  });

  it("shows Google Play as coming soon until a secure store URL is configured", () => {
    const { unmount } = render(<LandingPage />);
    expect(screen.getByText("Coming soon on Google Play")).toBeInTheDocument();
    unmount();
    const { unmount: again } = render(<LandingPage playStoreUrl="javascript:alert(1)" />);
    expect(screen.queryByRole("link", { name: "Get it on Google Play" })).toBeNull();
    again();
    render(<LandingPage playStoreUrl="https://play.google.com/store/apps/details?id=com.scraply.app" />);
    expect(screen.getByRole("link", { name: "Get it on Google Play" })).toHaveAttribute("href", expect.stringContaining("com.scraply.app"));
  });
});

describe("landing metadata", () => {
  it.each(["en", "tr"] as const)("keeps %s title and description within search limits and links both languages", lang => {
    const meta = landingMetadata(lang);
    const title = (meta.title as { absolute: string }).absolute;
    expect(title.length).toBeLessThanOrEqual(60);
    expect(String(meta.description).length).toBeLessThanOrEqual(155);
    expect(meta.alternates?.canonical).toBe(lang === "tr" ? "/tr" : "/");
    expect(meta.alternates?.languages).toEqual({ en: "/", tr: "/tr", "x-default": "/" });
    expect(meta.twitter).toMatchObject({ card: "summary_large_image" });
  });
});

describe("home routes", () => {
  async function renderRoute(lang: "en" | "tr", params: Record<string, string> = {}) {
    const { default: LandingRoute } = await import("@/components/landing/landing-route");
    render(await LandingRoute({ lang, searchParams: Promise.resolve(params) }));
  }

  it("shows the landing page to a signed-out visitor", async () => {
    mocks.claims.mockResolvedValue({ data: null, error: { name: "AuthSessionMissingError" } });
    await renderRoute("en");
    expect(screen.getByRole("heading", { level: 1 })).toHaveTextContent("Your memories deserve a little home.");
  });

  it("sends a signed-in visitor to the journal", async () => {
    mocks.claims.mockResolvedValue({ data: { claims: { sub: "user-1" } }, error: null });
    await expect(renderRoute("tr")).rejects.toMatchObject({ digest: "NEXT_REDIRECT;/journal" });
  });

  it("keeps the sign-in form for redirects from protected routes", async () => {
    await renderRoute("en", { auth: "session" });
    expect(screen.getByText(/couldn't verify your sign-in/i)).toBeInTheDocument();
    expect(mocks.claims).not.toHaveBeenCalled();
  });

  it("falls back to the landing page when the session check fails", async () => {
    mocks.claims.mockRejectedValue(new Error("network"));
    await renderRoute("en");
    expect(screen.getByRole("heading", { level: 1 })).toBeInTheDocument();
  });

  it("opens the sign-up form from the landing call to action", () => {
    render(<AuthForm initialMode="signup"/>);
    expect(screen.getByRole("heading", { name: "Create your journal" })).toBeInTheDocument();
  });
});

describe("app routes", () => {
  it.each(["journal", "login", "account"])("keeps /%s out of search results", async route => {
    const { metadata } = await import(`@/app/${route}/layout`);
    expect(metadata.robots).toEqual({ index: false, follow: false });
  });
});

describe("landing language attribute", () => {
  it("marks the page content with its own language so uppercase text never uses Turkish casing", () => {
    document.documentElement.lang = "tr";
    const { container } = render(<LandingPage lang="en" />);
    expect(container.querySelector(".landing")?.getAttribute("lang")).toBe("en");
  });
});
