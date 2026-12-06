"use client";

import Image from "next/image";
import Link from "next/link";
import { BookOpen, Check, Languages, LockKeyhole, Sticker, Smartphone, Target } from "lucide-react";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";
import "@/app/styles/components/landing.css";

const features = [
  { icon: BookOpen, title: "Pages that feel like paper", body: "Choose a cover, pick lined, dotted or grid paper and write in your own ink." },
  { icon: Sticker, title: "Photos, stickers and washi", body: "Drag photos, stickers and tape anywhere on the page. Templates for the day, the week, habits and mood." },
  { icon: Target, title: "A vision board for your goals", body: "Goal cards, collage layouts and affirmations on a cork board. Tick goals off as they come true." },
  { icon: LockKeyhole, title: "Private by design", body: "Every page is encrypted in your browser or phone first. Even the database cannot read your journal." },
  { icon: Smartphone, title: "One account, every device", body: "Start on the web and continue on your phone. Your journals stay in sync." },
  { icon: Languages, title: "Works in your language", body: "English and Turkish, with light and dark themes that follow your device." },
] as const;

const steps = [
  { title: "Create your account", body: "Sign up with your email. It takes less than a minute." },
  { title: "Save your recovery code", body: "It is the only way to reopen your journals if you forget your password." },
  { title: "Start writing", body: "Pick a cover and fill your first page." },
] as const;

export default function LandingPage({ playStoreUrl }: { playStoreUrl?: string }) {
  const { t } = useLanguage();
  const store = playStoreUrl?.startsWith("https://")
    ? <a className="landing-store" href={playStoreUrl} rel="noopener noreferrer">{t("Get it on Google Play")}</a>
    : <span className="landing-store" aria-disabled="true">{t("Coming soon on Google Play")}</span>;
  return <div className="landing">
    <header className="landing-nav">
      <Link className="landing-brand" href="/" aria-label={t("Scraply home")}><span className="landing-brand-mark"><Image src="/brand/pin-paper-icon.png" alt="" width={40} height={40} /></span>Scraply</Link>
      <nav className="landing-nav-links" aria-label="Main">
        <a href="#features">{t("Features")}</a>
        <a href="#privacy">{t("Privacy")}</a>
      </nav>
      <LanguageSwitcher className="landing-switcher"/>
      <Link className="landing-btn landing-btn-quiet" href="/login">{t("Sign in")}</Link>
    </header>

    <main>
      <section className="landing-hero">
        <div className="landing-hero-copy">
          <p className="landing-eyebrow">{t("Your private corner of memories")}</p>
          <h1>{t("Your journal, on paper again")}</h1>
          <p className="landing-lead">{t("Scraply is a private digital bullet journal with real paper charm: pages, photos, stickers and a vision board, all encrypted before they leave your device.")}</p>
          <div className="landing-cta">
            <Link className="landing-btn landing-btn-primary" href="/login?mode=signup">{t("Sign up free")}</Link>
            <a className="landing-btn landing-btn-secondary" href="#features">{t("See what's inside")}</a>
          </div>
          <div className="landing-store-row">{store}</div>
        </div>
        <div className="landing-art" role="img" aria-label={t("Journal preview")}>
          <p className="landing-hand landing-hand-top" aria-hidden="true">{t("a quieter mind,")}<br/>{t("a brighter you")}</p>
          <svg className="landing-flowers" viewBox="0 0 120 220" aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round">
            <path d="M60 220C58 170 52 120 30 60M60 220C62 160 70 110 92 40M60 220C60 150 58 90 62 20M58 180C40 150 20 140 8 120M62 170C80 140 100 130 112 112"/>
            {[[30,58],[24,70],[38,76],[92,38],[100,50],[84,52],[62,18],[56,30],[70,32],[8,118],[16,130],[112,110],[104,124],[46,100],[76,96]].map(([x,y],i)=><circle key={i} cx={x} cy={y} r={i%3===0?5:3.5} fill="currentColor" stroke="none" opacity={i%2?0.55:0.85}/>)}
          </svg>
          <div className="landing-shelf">
            <Image className="landing-book landing-book-1" src="/covers/journal-11.png" alt="" width={480} height={675} sizes="120px"/>
            <Image className="landing-book landing-book-2" src="/covers/journal-6.png" alt="" width={480} height={675} sizes="120px"/>
            <Image className="landing-book landing-book-3" src="/covers/journal-12.png" alt="" width={480} height={675} sizes="120px"/>
            <Image className="landing-book landing-book-4" src="/covers/journal-1.png" alt="" width={480} height={675} sizes="120px" priority/>
            <Image className="landing-book landing-book-5" src="/covers/journal-2.png" alt="" width={480} height={675} sizes="120px" priority/>
          </div>
          <div className="landing-plank"/>
          <div className="landing-sheet">
            <span className="landing-tape"/>
            <strong>{t("Today")}</strong>
            <p>{t("A long walk by the sea, lemonade and an old song.")}</p>
            <i/><i/><i/>
            <div className="landing-joys"><b>{t("Little joys")}</b><span><Check/>☀︎</span><span><Check/>♥</span></div>
          </div>
        </div>
      </section>

      <section className="landing-section" id="features" aria-labelledby="features-title">
        <h2 id="features-title">{t("Everything a paper journal does, and a little more")}</h2>
        <ul className="landing-grid">
          {features.map(({ icon: Icon, title, body }) => <li key={title} className="landing-card">
            <span className="landing-icon"><Icon aria-hidden="true"/></span>
            <h3>{t(title)}</h3>
            <p>{t(body)}</p>
          </li>)}
        </ul>
      </section>

      <section className="landing-section landing-privacy" id="privacy" aria-labelledby="privacy-title">
        <LockKeyhole aria-hidden="true"/>
        <div>
          <h2 id="privacy-title">{t("Private by design")}</h2>
          <p>{t("Every page is encrypted in your browser or phone first. Even the database cannot read your journal.")}</p>
        </div>
      </section>

      <section className="landing-section" aria-labelledby="how-title">
        <h2 id="how-title">{t("How it works")}</h2>
        <ol className="landing-steps">
          {steps.map(step => <li key={step.title}><h3>{t(step.title)}</h3><p>{t(step.body)}</p></li>)}
        </ol>
      </section>

      <section className="landing-final" aria-labelledby="final-title">
        <h2 id="final-title">{t("Your first page is waiting")}</h2>
        <p>{t("Free to start. No ads. Only you can read what you write.")}</p>
        <div className="landing-cta landing-cta-center">
          <Link className="landing-btn landing-btn-primary" href="/login?mode=signup">{t("Sign up free")}</Link>
          <Link className="landing-btn landing-btn-secondary" href="/login">{t("Sign in")}</Link>
        </div>
        <div className="landing-store-row">{store}</div>
      </section>
    </main>
    <footer className="landing-footer">© Scraply · <Link href="/privacy">{t("Privacy policy")}</Link> · <Link href="/account/delete">{t("Delete your account")}</Link></footer>
  </div>;
}
