import Image from "next/image";
import Link from "next/link";
import { ChevronDown, Images, KeyRound, LockKeyhole, Palette } from "lucide-react";
import { ThemeSwitcher } from "@/components/theme-switcher";
import { LANDING, type LandingLang } from "@/lib/landing-content";
import { SITE_URL } from "@/lib/site";
import "@/app/styles/components/landing.css";

const featureIcons = [LockKeyhole, Images, Palette];
const heroBooks = [
  { src: "/brand/hero-agenda-blue.webp", width: 482, height: 640 },
  { src: "/brand/hero-agenda-burgundy.webp", width: 446, height: 640 },
  { src: "/brand/hero-agenda-yellow.webp", width: 453, height: 640 },
] as const;

/** Server-rendered landing page. Copy is static per language (`/` English, `/tr` Turkish). */
export default function LandingPage({ lang = "en", playStoreUrl }: { lang?: LandingLang; playStoreUrl?: string }) {
  const c = LANDING[lang];
  const other = LANDING[lang === "en" ? "tr" : "en"];
  const store = playStoreUrl?.startsWith("https://")
    ? <a className="landing-store" href={playStoreUrl} rel="noopener noreferrer">{c.hero.play}</a>
    : <span className="landing-store">{c.hero.playSoon}</span>;
  const jsonLd = [
    { "@context": "https://schema.org", "@type": "Organization", name: "Scraply", url: SITE_URL, logo: `${SITE_URL}/icon.png` },
    {
      "@context": "https://schema.org", "@type": "SoftwareApplication", name: "Scraply", applicationCategory: "LifestyleApplication",
      operatingSystem: "Web, Android", description: c.meta.description, url: `${SITE_URL}${c.path === "/" ? "" : c.path}`, inLanguage: lang,
      offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
    },
    {
      "@context": "https://schema.org", "@type": "FAQPage", inLanguage: lang,
      mainEntity: c.faq.items.map(item => ({ "@type": "Question", name: item.q, acceptedAnswer: { "@type": "Answer", text: item.a } })),
    },
  ];
  return <div className="landing">
    <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd).replace(/</g, "\\u003c") }}/>
    <header className="landing-nav">
      <Link className="landing-brand" href={c.path} aria-label={c.nav.home}><Image src="/brand/app-icon.webp" alt="" width={40} height={40} priority/><span>Scraply</span></Link>
      <nav className="landing-nav-tools" aria-label={c.nav.label}>
        <div className="landing-pill landing-pill-header" role="group" aria-label={c.nav.language}>
          <Link href="/" hrefLang="en" lang="en" aria-current={lang === "en" ? "true" : undefined}>EN</Link>
          <Link href="/tr" hrefLang="tr" lang="tr" aria-current={lang === "tr" ? "true" : undefined}>TR</Link>
          <ThemeSwitcher language={lang}/>
        </div>
        <Link className="landing-btn landing-btn-ghost" href="/login">{c.nav.signIn}</Link>
        <Link className="landing-btn landing-btn-primary landing-nav-start" href="/login?mode=signup">{c.nav.start}</Link>
      </nav>
    </header>

    <main>
      <div className="landing-decor" aria-hidden="true">
        <Image className="landing-decor-item landing-decor-left" src="/brand/decor-2.webp" alt="" width={582} height={640} sizes="200px" loading="lazy"/>
        <Image className="landing-decor-item landing-decor-right" src="/brand/decor-1.webp" alt="" width={394} height={640} sizes="160px" loading="lazy"/>
      </div>
      <section className="landing-hero" aria-labelledby="hero-title">
        <div className="landing-hero-copy">
          <p className="landing-eyebrow">{c.hero.eyebrow}</p>
          <h1 id="hero-title">{c.hero.title}</h1>
          <p className="landing-lead">{c.hero.lead}</p>
          <div className="landing-cta">
            <Link className="landing-btn landing-btn-primary" href="/login?mode=signup">{c.hero.start}</Link>
            <a className="landing-link" href="#how">{c.hero.how}</a>
          </div>
          <div className="landing-store-row">{store}</div>
        </div>
        <div className="landing-art" role="group" aria-label={c.hero.art}>
          <div className="landing-books">
            {heroBooks.map((book, i) => <Image key={book.src} className={`landing-book landing-book-${i + 1}`} src={book.src} alt={c.hero.alts[i]} width={book.width} height={book.height} sizes="(max-width: 650px) 30vw, 180px" priority/>)}
          </div>
          <Image className="landing-shelf" src="/brand/hero-shelf.webp" alt="" width={1100} height={69} sizes="(max-width: 650px) 90vw, 520px" priority/>
        </div>
      </section>

      <div className="landing-interlude landing-interlude-left" aria-hidden="true">
        <Image src="/brand/decor-2.webp" alt="" width={582} height={640} sizes="110px" loading="lazy"/>
      </div>


      <section className="landing-section" aria-labelledby="features-title">
        <h2 id="features-title">{c.features.title}</h2>
        <ul className="landing-grid">
          {c.features.items.map((item, i) => { const Icon = featureIcons[i]; return <li key={item.title} className="landing-card">
            <Icon className="landing-icon" aria-hidden="true"/>
            <h3>{item.title}</h3>
            <p>{item.body}</p>
          </li>; })}
        </ul>
      </section>

      <section className="landing-section" id="how" aria-labelledby="how-title">
        <h2 id="how-title">{c.how.title}</h2>
        <ol className="landing-steps">
          {c.how.steps.map((step, i) => <li key={step.title}><span className="landing-step-number" aria-hidden="true">{i + 1}</span><h3>{step.title}</h3><p>{step.body}</p></li>)}
        </ol>
      </section>

      <div className="landing-interlude landing-interlude-right" aria-hidden="true">
        <Image src="/brand/decor-1.webp" alt="" width={394} height={640} sizes="110px" loading="lazy"/>
      </div>


      <section className="landing-section landing-security" id="security" aria-labelledby="security-title">
        <KeyRound className="landing-icon landing-security-icon" aria-hidden="true"/>
        <div>
          <h2 id="security-title">{c.security.title}</h2>
          <p>{c.security.body}</p>
          <h3>{c.security.recoveryTitle}</h3>
          <p>{c.security.recovery}</p>
        </div>
      </section>

      <section className="landing-section landing-faq" id="faq" aria-labelledby="faq-title">
        <h2 id="faq-title">{c.faq.title}</h2>
        <div className="landing-faq-list">
          {c.faq.items.map(item => <details key={item.q}>
            <summary><span>{item.q}</span><ChevronDown aria-hidden="true"/></summary>
            <p>{item.a}</p>
          </details>)}
        </div>
      </section>

      <section className="landing-final" aria-labelledby="final-title">
        <h2 id="final-title">{c.cta.title}</h2>
        <p>{c.cta.body}</p>
        <div className="landing-cta landing-cta-center">
          <Link className="landing-btn landing-btn-primary" href="/login?mode=signup">{c.cta.start}</Link>
        </div>
      </section>
    </main>
    <footer className="landing-footer">
      <nav aria-label="Footer">
        <Link href="/privacy">{c.footer.privacy}</Link>
        <Link href="/privacy">{c.footer.security}</Link>
        <Link href={other.path} hrefLang={other.lang} lang={other.lang}>{other.lang === "tr" ? "Türkçe" : "English"}</Link>
      </nav>
      <div className="landing-pill landing-pill-footer" role="group" aria-label={c.nav.language}>
        <Link href="/" hrefLang="en" lang="en" aria-current={lang === "en" ? "true" : undefined}>EN</Link>
        <Link href="/tr" hrefLang="tr" lang="tr" aria-current={lang === "tr" ? "true" : undefined}>TR</Link>
        <ThemeSwitcher language={lang}/>
      </div>
      <p>© {new Date().getFullYear()} Scraply. {c.footer.rights}</p>
    </footer>
  </div>;
}
