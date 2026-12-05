"use client";

import "@/app/styles/components/account.css";

import Image from "next/image";
import Link from "next/link";
import { LanguageSwitcher, useLanguage } from "@/components/language-switcher";

type Section = { title: string; body: string[] };
type Copy = { draft: string; title: string; updated: string; sections: Section[]; delete: string; home: string };

// DRAFT: written for review by the app owner. Not legal advice; have it checked before publishing to Google Play.
const en: Copy = {
  draft: "DRAFT – this text has not been reviewed yet and must be checked by the app owner before release.",
  title: "Privacy policy",
  updated: "Last updated: December 2026 (draft)",
  home: "Back to home",
  delete: "Delete your account",
  sections: [
    { title: "What Pin & Paper is", body: ["Pin & Paper is a private journal for the web and Android. Your account works on both."] },
    { title: "What we store", body: [
      "Your email address and a password-protected sign-in, handled by our hosting provider Supabase.",
      "Your journals, pages, stickers and photos, stored only in encrypted form. They are encrypted on your device with a key derived from your password before they are uploaded.",
      "Technical data needed to run the service, such as when a journal was last changed and how much storage you use.",
    ] },
    { title: "What we cannot read", body: ["We and our hosting provider cannot read your journal content or photos. If you lose both your password and your recovery code, the content cannot be recovered by anyone."] },
    { title: "What we do not do", body: ["No ads, no selling of data, no third-party advertising or analytics trackers. The Android app asks for access to your photos only when you choose to add a picture."] },
    { title: "Where data is kept", body: ["Data is stored with Supabase. The hosting region is chosen by the app owner [to be completed before release]."] },
    { title: "Your choices", body: [
      "You can export a backup of your journals at any time.",
      "You can delete your account in the app (Settings) or on the web page below. Deletion removes your account, journals and photos from our servers permanently.",
    ] },
    { title: "Contact", body: ["[Contact email of the app owner – to be completed before release]"] },
  ],
};

const tr: Copy = {
  draft: "TASLAK – bu metin henüz incelenmedi; yayından önce uygulama sahibi tarafından kontrol edilmelidir.",
  title: "Gizlilik politikası",
  updated: "Son güncelleme: Aralık 2026 (taslak)",
  home: "Ana sayfaya dön",
  delete: "Hesabını sil",
  sections: [
    { title: "Pin & Paper nedir", body: ["Pin & Paper, web ve Android için özel bir günlük defteridir. Hesabın ikisinde de çalışır."] },
    { title: "Neleri saklıyoruz", body: [
      "E-posta adresin ve parolayla korunan girişin; bunu barındırma sağlayıcımız Supabase yönetir.",
      "Defterlerin, sayfaların, çıkartmaların ve fotoğrafların; yalnızca şifreli biçimde. Yüklenmeden önce, parolandan türetilen bir anahtarla cihazında şifrelenir.",
      "Hizmetin çalışması için gereken teknik veriler; örneğin bir defterin en son ne zaman değiştiği ve ne kadar depolama kullandığın.",
    ] },
    { title: "Neleri okuyamayız", body: ["Biz ve barındırma sağlayıcımız defter içeriğini veya fotoğraflarını okuyamayız. Parolanı ve kurtarma kodunu ikisini birden kaybedersen içerik kimse tarafından geri getirilemez."] },
    { title: "Neleri yapmayız", body: ["Reklam yok, veri satışı yok, üçüncü taraf reklam veya analiz izleyicisi yok. Android uygulaması fotoğraflarına yalnızca sen bir resim eklemeyi seçtiğinde erişim ister."] },
    { title: "Veriler nerede tutulur", body: ["Veriler Supabase'de saklanır. Barındırma bölgesini uygulama sahibi seçer [yayından önce tamamlanacak]."] },
    { title: "Seçeneklerin", body: [
      "Defterlerinin yedeğini istediğin zaman dışa aktarabilirsin.",
      "Hesabını uygulamada (Ayarlar) veya aşağıdaki web sayfasında silebilirsin. Silme, hesabını, defterlerini ve fotoğraflarını sunucularımızdan kalıcı olarak kaldırır.",
    ] },
    { title: "İletişim", body: ["[Uygulama sahibinin iletişim e-postası – yayından önce tamamlanacak]"] },
  ],
};

export function PrivacyPage() {
  const { language } = useLanguage();
  const copy = language === "tr" ? tr : en;
  return <main className="auth-screen">
    <article className="auth-paper privacy-page">
      <LanguageSwitcher/>
      <div className="auth-mark"><Image src="/brand/pin-paper-icon.png" alt="" width={24} height={24} /><span>PIN & PAPER</span></div>
      <p className="privacy-draft" role="note">{copy.draft}</p>
      <h1>{copy.title}</h1>
      <p className="auth-kicker">{copy.updated}</p>
      {copy.sections.map(section => <section key={section.title}>
        <h2>{section.title}</h2>
        {section.body.map(line => <p key={line}>{line}</p>)}
      </section>)}
      <p><Link href="/account/delete">{copy.delete}</Link> · <Link href="/">{copy.home}</Link></p>
    </article>
  </main>;
}
