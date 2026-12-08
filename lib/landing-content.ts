export type LandingLang = "en" | "tr";

/** Landing copy is static per language (/ is English, /tr is Turkish) so the page is fully server-rendered. */
export type LandingCopy = {
  lang: LandingLang;
  path: string;
  meta: { title: string; description: string; ogAlt: string };
  nav: { label: string; signIn: string; start: string; language: string; home: string };
  hero: { eyebrow: string; title: string; lead: string; start: string; how: string; art: string; alts: [string, string, string]; play: string; playSoon: string };
  features: { title: string; items: { title: string; body: string }[] };
  how: { title: string; steps: { title: string; body: string }[] };
  security: { title: string; body: string; recoveryTitle: string; recovery: string };
  faq: { title: string; items: { q: string; a: string }[] };
  cta: { title: string; body: string; start: string };
  footer: { privacy: string; security: string; rights: string };
};

export const LANDING: Record<LandingLang, LandingCopy> = {
  en: {
    lang: "en",
    path: "/",
    meta: {
      title: "Scraply · Encrypted digital journal and memory book",
      description: "Collect your thoughts, photos and little joys in one place. An end-to-end encrypted digital journal that only you can read.",
      ogAlt: "Scraply: three journal covers on a wooden shelf",
    },
    nav: { label: "Main", signIn: "Sign in", start: "Start for free", language: "Language", home: "Scraply home" },
    hero: {
      eyebrow: "Encrypted digital journal",
      title: "Your little corner, full of memories",
      lead: "Collect your thoughts, photos and little joys in one place. Because it is end-to-end encrypted, only you can read your memories.",
      start: "Start for free",
      how: "How does it work?",
      art: "Three real journal covers on a wooden shelf",
      alts: ["Aged leather journal with metal corners and a moon charm", "Brown leather journal with a silver feather charm on a chain", "Dusty rose leather journal with a gold elastic band"],
      play: "Get it on Google Play",
      playSoon: "Coming soon on Google Play",
    },
    features: {
      title: "Everything a paper journal does, and a little more",
      items: [
        { title: "End-to-end encrypted", body: "Every page is locked on your device before it is saved." },
        { title: "Photos and notes", body: "Drop photos, stickers and handwriting anywhere on the page." },
        { title: "Covers made for you", body: "Choose real leather and linen covers, or colour your own." },
      ],
    },
    how: {
      title: "How it works",
      steps: [
        { title: "Pick a cover", body: "Start a new journal with a cover that feels like yours." },
        { title: "Decorate your pages", body: "Write, paste photos, add stickers and washi tape." },
        { title: "Keep it encrypted", body: "Your journal is locked on your device. Only you hold the key." },
      ],
    },
    security: {
      title: "Private, in plain words",
      body: "Scraply locks every page on your phone or in your browser before it leaves your device. Our servers only store scrambled data, so nobody at Scraply, and nobody who breaks into the database, can read what you wrote.",
      recoveryTitle: "Why the recovery code matters",
      recovery: "Because only you hold the key, we cannot reset it for you. The recovery code you save on your first sign-in is the one way to reopen your journals if you forget your password. Keep it somewhere safe.",
    },
    faq: {
      title: "Questions, answered",
      items: [
        { q: "Who can read my data?", a: "Only you. Pages and photos are encrypted on your device with a key we never see, so Scraply and our servers store only unreadable data." },
        { q: "What happens if I forget my password?", a: "Use the recovery code you saved when you first signed in. It reopens your journals. Without the password or the code, nobody can recover them, not even us." },
        { q: "Is it free?", a: "Yes, you can start for free. Every account includes 250 MB of encrypted storage." },
        { q: "Can I use it on my phone?", a: "Yes. Scraply works in your phone's browser, and the Android app is coming to Google Play. It is the same account, and your journals stay in sync." },
        { q: "Can I take my journals with me?", a: "Yes. You can export your journals from your account menu and import them again whenever you like." },
      ],
    },
    cta: { title: "Ready to write your first moment?", body: "It takes less than a minute to start.", start: "Start for free" },
    footer: { privacy: "Privacy policy", security: "Data security", rights: "All rights reserved." },
  },
  tr: {
    lang: "tr",
    path: "/tr",
    meta: {
      title: "Scraply · Şifreli dijital günlük ve anı defteri",
      description: "Düşüncelerini, fotoğraflarını ve küçük mutluluklarını tek yerde topla. Uçtan uca şifreli dijital günlük: anılarını yalnızca sen okuyabilirsin.",
      ogAlt: "Scraply: ahşap rafta üç defter kapağı",
    },
    nav: { label: "Ana menü", signIn: "Giriş yap", start: "Ücretsiz başla", language: "Dil", home: "Scraply ana sayfa" },
    hero: {
      eyebrow: "Şifreli dijital günlük",
      title: "Küçük köşen, anılarınla dolu",
      lead: "Düşüncelerini, fotoğraflarını ve küçük mutluluklarını tek bir yerde topla. Uçtan uca şifreli olduğu için anılarını yalnızca sen okuyabilirsin.",
      start: "Ücretsiz başla",
      how: "Nasıl çalışır?",
      art: "Ahşap rafta üç gerçek defter kapağı",
      alts: ["Metal köşeli ve hilal süslü eskitilmiş deri defter", "Zincirli gümüş tüy süslü kahverengi deri defter", "Altın sarısı lastik bantlı toz pembe deri defter"],
      play: "Google Play'den indir",
      playSoon: "Yakında Google Play'de",
    },
    features: {
      title: "Kâğıt bir günlüğün yaptığı her şey, biraz da fazlası",
      items: [
        { title: "Uçtan uca şifreli", body: "Her sayfa kaydedilmeden önce cihazında kilitlenir." },
        { title: "Fotoğraf ve notlar", body: "Fotoğrafı, çıkartmayı ve el yazını sayfanın her yerine bırak." },
        { title: "Sana özel kapaklar", body: "Gerçek deri ve keten kapaklardan seç ya da kendi rengini ver." },
      ],
    },
    how: {
      title: "Nasıl çalışır",
      steps: [
        { title: "Kapak seç", body: "Sana yakın hissettiren bir kapakla yeni bir defter başlat." },
        { title: "Sayfalarını süsle", body: "Yaz, fotoğraf yapıştır, çıkartma ve washi bant ekle." },
        { title: "Şifreli olarak sakla", body: "Defterin cihazında kilitlenir. Anahtar yalnızca sende." },
      ],
    },
    security: {
      title: "Gizlilik, sade bir dille",
      body: "Scraply her sayfayı cihazından çıkmadan önce telefonunda ya da tarayıcında kilitler. Sunucularımız yalnızca karıştırılmış veriyi saklar. Bu yüzden Scraply'de kimse ve veritabanına sızan kimse yazdıklarını okuyamaz.",
      recoveryTitle: "Kurtarma kodu neden önemli?",
      recovery: "Anahtar yalnızca sende olduğu için onu senin yerine sıfırlayamayız. İlk girişte kaydettiğin kurtarma kodu, şifreni unutursan defterlerini yeniden açmanın tek yoludur. Güvenli bir yerde sakla.",
    },
    faq: {
      title: "Merak edilenler",
      items: [
        { q: "Verilerimi kim okuyabilir?", a: "Yalnızca sen. Sayfalar ve fotoğraflar, bizim hiç görmediğimiz bir anahtarla cihazında şifrelenir. Scraply ve sunucularımız yalnızca okunamayan veri saklar." },
        { q: "Şifremi unutursam ne olur?", a: "İlk girişte kaydettiğin kurtarma kodunu kullan, defterlerini yeniden açar. Şifre ya da kod olmadan kimse onları geri getiremez, biz de dahil." },
        { q: "Ücretsiz mi?", a: "Evet, ücretsiz başlayabilirsin. Her hesapta 250 MB şifreli depolama alanı var." },
        { q: "Telefonda kullanabilir miyim?", a: "Evet. Scraply telefonunun tarayıcısında çalışır, Android uygulaması da yakında Google Play'de. Hesap aynı, defterlerin eşzamanlı kalır." },
        { q: "Defterlerimi yanımda götürebilir miyim?", a: "Evet. Defterlerini hesap menüsünden dışa aktarabilir ve istediğin zaman yeniden içe aktarabilirsin." },
      ],
    },
    cta: { title: "İlk anını yazmaya hazır mısın?", body: "Başlamak bir dakikadan kısa sürer.", start: "Ücretsiz başla" },
    footer: { privacy: "Gizlilik politikası", security: "Veri güvenliği", rights: "Tüm hakları saklıdır." },
  },
};
