import { act, fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import LandingPage from "@/components/landing/landing-page";
import AuthForm from "@/components/auth-form";
import { loadDictionary, translate } from "@/lib/i18n";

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
  it("introduces the product and links to sign up and sign in", () => {
    render(<LandingPage />);
    expect(screen.getByRole("heading", { level: 1, name: "Your journal, on paper again" })).toBeInTheDocument();
    for (const link of screen.getAllByRole("link", { name: "Sign up free" })) expect(link).toHaveAttribute("href", "/login?mode=signup");
    for (const link of screen.getAllByRole("link", { name: "Sign in" })) expect(link).toHaveAttribute("href", "/login");
    expect(screen.getAllByRole("heading", { level: 3 }).length).toBeGreaterThanOrEqual(6);
  });

  it("shows Google Play as coming soon until a store URL is configured", () => {
    const { unmount } = render(<LandingPage />);
    expect(screen.getAllByText("Coming soon on Google Play").length).toBeGreaterThan(0);
    expect(screen.queryByRole("link", { name: "Get it on Google Play" })).toBeNull();
    unmount();
    render(<LandingPage playStoreUrl="https://play.google.com/store/apps/details?id=com.scraply.app" />);
    expect(screen.getAllByRole("link", { name: "Get it on Google Play" })[0]).toHaveAttribute("href", expect.stringContaining("com.scraply.app"));
  });

  it("never links an insecure or script store URL", () => {
    render(<LandingPage playStoreUrl="javascript:alert(1)" />);
    expect(screen.queryByRole("link", { name: "Get it on Google Play" })).toBeNull();
  });

  it("switches to Turkish", async () => {
    render(<LandingPage />);
    act(() => { fireEvent.click(screen.getByRole("button", { name: "TR" })); });
    expect(await screen.findByRole("heading", { level: 1, name: "Defterin yeniden kâğıtta" })).toBeInTheDocument();
    expect(screen.getAllByRole("link", { name: "Ücretsiz kaydol" }).length).toBeGreaterThan(0);
  });

  it("has Turkish copy for every landing string", async () => {
    const source = (await import("node:fs")).readFileSync("components/landing/landing-page.tsx", "utf8");
    const strings = [...source.matchAll(/(?:title|body): "([^"]+)"/g)].map(m => m[1]);
    expect(strings.length).toBeGreaterThanOrEqual(18);
    await loadDictionary("tr");
    for (const s of strings) expect(translate("tr", s), s).not.toBe(s);
  });
});

describe("home route", () => {
  it("shows the landing page to a signed-out visitor", async () => {
    mocks.claims.mockResolvedValue({ data: null, error: { name: "AuthSessionMissingError" } });
    const { default: HomePage } = await import("@/app/page");
    render(await HomePage({ searchParams: Promise.resolve({}) }));
    expect(screen.getByRole("heading", { level: 1 })).toHaveTextContent("Your journal, on paper again");
  });

  it("sends a signed-in visitor to the journal", async () => {
    mocks.claims.mockResolvedValue({ data: { claims: { sub: "user-1" } }, error: null });
    const { default: HomePage } = await import("@/app/page");
    await expect(HomePage({ searchParams: Promise.resolve({}) })).rejects.toMatchObject({ digest: "NEXT_REDIRECT;/journal" });
  });

  it("keeps the sign-in form for redirects from protected routes", async () => {
    const { default: HomePage } = await import("@/app/page");
    render(await HomePage({ searchParams: Promise.resolve({ auth: "session" }) }));
    expect(screen.getByText(/couldn't verify your sign-in/i)).toBeInTheDocument();
    expect(mocks.claims).not.toHaveBeenCalled();
  });

  it("falls back to the landing page when the session check fails", async () => {
    mocks.claims.mockRejectedValue(new Error("network"));
    const { default: HomePage } = await import("@/app/page");
    render(await HomePage({ searchParams: Promise.resolve({}) }));
    expect(screen.getByRole("heading", { level: 1 })).toBeInTheDocument();
  });

  it("opens the sign-up form from the landing call to action", () => {
    render(<AuthForm initialMode="signup"/>);
    expect(screen.getByRole("heading", { name: "Create your journal" })).toBeInTheDocument();
  });
});
