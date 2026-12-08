/// English source strings with Turkish translations, like lib/i18n.ts.
library;

import 'package:material_ui/material_ui.dart';

enum AppLanguage { en, tr }

class L10n extends InheritedWidget {
  const L10n({super.key, required this.language, required super.child});

  final AppLanguage language;

  static AppLanguage of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<L10n>()?.language ?? AppLanguage.en;

  @override
  bool updateShouldNotify(L10n oldWidget) => oldWidget.language != language;
}

String translate(AppLanguage language, String source) =>
    language == AppLanguage.tr ? (_turkish[source] ?? source) : source;

extension L10nContext on BuildContext {
  String t(String source) => translate(L10n.of(this), source);
}

/// Shows "Page 3" as "Sayfa 3" without changing the stored name.
String displayPageName(BuildContext context, String name) {
  final match = RegExp(r'^Page (\d+)$').firstMatch(name);
  return match != null ? '${context.t('Page')} ${match.group(1)}' : context.t(name);
}

const _turkish = <String, String>{
  // Recovery code (lib/i18n.ts)
  'If you forget your password, this code is the only way to open your journals. Scraply never stores it and cannot show it again.':
      'Şifreni unutursan defterlerini açmanın tek yolu bu koddur. Scraply bu kodu saklamaz ve bir daha gösteremez.',
  'Copy code': 'Kodu kopyala',
  'Type the last 4 characters of the code': 'Kodun son 4 karakterini yaz',
  'Those characters do not match the end of the code.': 'Bu karakterler kodun sonuyla eşleşmiyor.',
  'I saved it — continue': 'Kaydettim — devam et',
  'Where is my recovery code?': 'Kurtarma kodum nerede?',
  'It was shown once, on the “Save your recovery code” screen right after your first sign-in (on the web or in the app). It is a long code of letters and numbers.': 'Kod, ilk girişinden hemen sonra (web\'de ya da uygulamada) “Kurtarma kodunu sakla” ekranında bir kez gösterildi. Harf ve rakamlardan oluşan uzun bir koddur.',
  'Look in your password manager, notes, screenshots, a downloaded scraply-recovery-code.txt file, or a printout.': 'Şifre yöneticine, notlarına, ekran görüntülerine, indirilen scraply-recovery-code.txt dosyasına veya bir çıktıya bak.',
  'Scraply never stores it, so we cannot look it up or email it to you.':
      'Scraply bu kodu saklamaz; bu yüzden senin için bulamaz veya e-postayla gönderemeyiz.',
  'I don\'t have my recovery code': 'Kurtarma kodum yok',
  'Start over without the code': 'Kod olmadan baştan başla',
  'Without the recovery code, your current journals cannot be opened by anyone, including us.':
      'Kurtarma kodu olmadan mevcut defterlerini biz dahil hiç kimse açamaz.',
  'You can keep this account and start again: this permanently deletes every journal, page and photo in it, sets your new password and gives you a new recovery code.': 'Bu hesabı koruyup yeniden başlayabilirsin: hesaptaki tüm defterler, sayfalar ve fotoğraflar kalıcı olarak silinir, yeni şifren ayarlanır ve yeni bir kurtarma kodu alırsın.',
  'I understand that my current journals and photos will be permanently deleted and cannot be recovered.':
      'Mevcut defterlerimin ve fotoğraflarımın kalıcı olarak silineceğini ve kurtarılamayacağını anlıyorum.',
  'Type {word} to confirm': 'Onaylamak için {word} yaz',
  'Starting over…': 'Baştan başlanıyor…',
  'Delete everything and start over': 'Her şeyi sil ve baştan başla',
  'Forgot password?': 'Şifremi unuttum',
  'Enter your email first.': 'Önce e-posta adresini gir.',
  'If an account exists for this email, a reset link has been sent. Check spam too. Open it in the browser you usually use: it may still hold your journal key. Otherwise you will need your Scraply recovery code.': 'Bu e-posta için bir hesap varsa şifre sıfırlama bağlantısı gönderildi. Gereksiz posta klasörünü de kontrol et. Bağlantıyı genellikle kullandığın tarayıcıda aç: defter anahtarın orada hâlâ kayıtlı olabilir. Değilse Scraply kurtarma kodun gerekecek.',
  'Your recovery code is never stored, so it cannot be shown again. You can create a new one at any time: the old code stops working, and your journals stay as they are.': 'Kurtarma kodun hiçbir yerde saklanmaz, bu yüzden yeniden gösterilemez. İstediğin zaman yeni bir kod oluşturabilirsin: eski kod çalışmaz olur, defterlerin olduğu gibi kalır.',
  'Creating…': 'Oluşturuluyor…',
  'Create a new recovery code': 'Yeni kurtarma kodu oluştur',
  'Save a recovery code': 'Bir kurtarma kodu kaydet',
  'You have not confirmed saving your recovery code. Without it, a forgotten password means losing your journals. Create a new one and keep it safe.': 'Kurtarma kodunu kaydettiğini onaylamadın. Kod olmadan, unutulan bir şifre defterlerini kaybetmek demek. Yeni bir kod oluştur ve güvenle sakla.',
  'Create recovery code': 'Kurtarma kodu oluştur',
  'Good places: a password manager, or written down and kept at home. Avoid keeping it only on this phone.':
      'İyi yerler: bir şifre yöneticisi ya da yazıp evde sakladığın bir kâğıt. Yalnızca bu telefonda tutma.',
  'I saved my recovery code somewhere safe outside this phone.':
      'Kurtarma kodumu bu telefonun dışında güvenli bir yere kaydettim.',
  'Create a new code. The old one stops working.': 'Yeni bir kod oluştur. Eskisi çalışmaz olur.',
  // Errors shared with the web (lib/i18n.ts)
  'Your encrypted storage is full (250 MB). Remove unused journals or reduce page content before adding more images.': 'Şifreli depolaman dolu (250 MB). Yeni görsel eklemeden önce kullanmadığın defterleri kaldır veya sayfa içeriğini azalt.',
  'This page is too large to save. Move some content to another page and try again.':
      'Bu sayfa kaydedilemeyecek kadar büyük. İçeriğin bir kısmını başka sayfaya taşı ve yeniden dene.',
  'This group of pages is too large to save at once. Save fewer pages at a time.':
      'Bu sayfa grubu tek seferde kaydedilemeyecek kadar büyük. Daha az sayfayı aynı anda kaydet.',
  'This journal changed on another device or tab. Your draft is safe here. Save it as a separate journal to keep both versions.': 'Bu defter başka bir cihazda veya sekmede değişti. Taslağın bu cihazda güvende. İki sürümü de korumak için taslağını ayrı bir defter olarak kaydet.',
  'Keep both versions': 'İki sürümü de koru',
  'Save draft as a separate journal': 'Taslağı ayrı defter olarak kaydet',
  'Separate copy': 'Ayrı kopya',
  'Discard my draft and open cloud version': 'Taslağımı bırak ve bulut sürümünü aç',
  'This photo is still larger than 2 MB after compression. Choose a smaller image.':
      'Bu fotoğraf sıkıştırıldıktan sonra da 2 MB\'tan büyük. Daha küçük bir görsel seç.',
  'Images must be 10 MB or smaller.': 'Görseller en fazla 10 MB olabilir.',
  'This image format could not be opened. Try a JPG, PNG, or WebP image.':
      'Bu görsel biçimi açılamadı. JPG, PNG veya WebP bir görsel dene.',
  'Your account password is valid, but it no longer opens the journal encryption key. Use your recovery code to reconnect it.': 'Hesap şifren doğru, ancak artık defter şifreleme anahtarını açmıyor. Yeniden bağlamak için kurtarma kodunu kullan.',
  'That recovery code does not match this account.': 'Bu kurtarma kodu bu hesapla eşleşmiyor.',
  // Auth
  'Sign in': 'Giriş yap',
  'Create account': 'Hesap oluştur',
  'Email': 'E-posta',
  'Password': 'Şifre',
  'Your private, encrypted journal': 'Özel ve şifreli günlüğün',
  'Same account on web and mobile.': 'Web ve mobilde aynı hesap.',
  'Check your email to confirm your account.': 'Hesabını onaylamak için e-postanı kontrol et.',
  'Already have an account? Sign in': 'Hesabın var mı? Giriş yap',
  'New here? Create an account': 'Yeni misin? Hesap oluştur',
  'Use recovery code': 'Kurtarma kodunu kullan',
  'Recovery code': 'Kurtarma kodu',
  'New password': 'Yeni şifre',
  'Reset password and unlock': 'Şifreyi sıfırla ve kilidi aç',
  'Unlock your journals': 'Defterlerinin kilidini aç',
  'Enter your password to open your encryption key on this device.':
      'Şifreleme anahtarını bu cihazda açmak için şifreni gir.',
  'Unlock': 'Kilidi aç',
  'Sign out': 'Çıkış yap',
  'Delete account': 'Hesabı sil',
  'Delete your account': 'Hesabını sil',
  'This permanently deletes your account, every journal, every page and every photo stored in Scraply. It cannot be undone and we cannot recover it for you.': 'Bu işlem hesabını ve Scraply\'da saklanan tüm defter, sayfa ve fotoğrafları kalıcı olarak siler. Geri alınamaz ve senin için de kurtaramayız.',
  'I understand that this permanently deletes everything and cannot be undone.':
      'Bunun her şeyi kalıcı olarak sildiğini ve geri alınamayacağını anlıyorum.',
  'Delete my account permanently': 'Hesabımı kalıcı olarak sil',
  'Deleting…': 'Siliniyor…',
  'That password is not correct.': 'Bu şifre doğru değil.',
  'Some photos could not be removed yet. Nothing else was lost; please try again in a moment.':
      'Bazı fotoğraflar henüz kaldırılamadı. Başka bir şey kaybolmadı; birazdan yeniden dene.',
  'Save your recovery code': 'Kurtarma kodunu sakla',
  'This code is the only way to open your journals if you forget your password. We cannot show it again.':
      'Şifreni unutursan defterlerini açmanın tek yolu bu kod. Bir daha gösteremeyiz.',
  'Copy': 'Kopyala',
  'Copied': 'Kopyalandı',
  'I saved it': 'Kaydettim',
  'Enter a valid email address.': 'Geçerli bir e-posta adresi gir.',
  'Use at least 8 characters.': 'En az 8 karakter kullan.',
  'Authentication could not finish. Check your connection and try again.':
      'Giriş tamamlanamadı. Bağlantını kontrol edip yeniden dene.',
  // Library
  'Your journals': 'Defterlerin',
  'Continue writing': 'Yazmaya devam et',
  'Create your first journal': 'İlk defterini oluştur',
  'New journal': 'Yeni defter',
  'Grid view': 'Izgara görünümü',
  'Shelf view': 'Raf görünümü',
  'Create journal': 'Defter oluştur',
  'Set up your journal': 'Defterini hazırla',
  'Untitled Journal': 'İsimsiz Defter',
  'Title': 'Başlık',
  'Label': 'Etiket',
  'Cover': 'Kapak',
  'No journals yet': 'Henüz defter yok',
  'Start your first journal. Everything is encrypted on this phone before it is saved.':
      'İlk defterini başlat. Her şey kaydedilmeden önce bu telefonda şifrelenir.',
  'Storage': 'Depolama',
  'of': '/',
  'Rename': 'Yeniden adlandır',
  'Delete journal': 'Defteri sil',
  'Delete': 'Sil',
  'Cancel': 'Vazgeç',
  'Save': 'Kaydet',
  'This deletes every page and photo in this journal on all your devices.':
      'Bu, defterdeki tüm sayfaları ve fotoğrafları tüm cihazlarında siler.',
  'Try again': 'Yeniden dene',
  // Settings
  'Settings': 'Ayarlar',
  'Appearance': 'Görünüm',
  'System': 'Sistem',
  'Light': 'Açık',
  'Dark': 'Koyu',
  'Language': 'Dil',
  'High-security mode': 'Yüksek güvenlik modu',
  'Ask for your password every time the app opens.': 'Uygulama her açıldığında şifreni sor.',
  // Journal
  'Page': 'Sayfa',
  'Today': 'Bugün',
  'Add page': 'Sayfa ekle',
  'Delete page': 'Sayfayı sil',
  'Edit page': 'Sayfayı düzenle',
  'Add photo': 'Fotoğraf ekle',
  'Add sticker': 'Çıkartma ekle',
  'Note': 'Not',
  'Little joys': 'Küçük mutluluklar',
  'little joys': 'küçük mutluluklar',
  'Add a joy': 'Mutluluk ekle',
  'To-do list': 'Yapılacaklar listesi',
  'Add a task': 'Görev ekle',
  'Hide page borders': 'Sayfa kenarlıklarını gizle',
  'Paper': 'Kağıt',
  'Ink': 'Mürekkep',
  'Sun day': 'Paz',
  'Mon': 'Pzt', 'Tue': 'Sal', 'Wed': 'Çar', 'Thu': 'Per', 'Fri': 'Cum', 'Sat': 'Cmt',
  'Short note…': 'Kısa not…',
  'Life area': 'Yaşam alanı',
  'Add goal': 'Hedef ekle',
  'Board is full': 'Pano dolu',
  'No goals yet.': 'Henüz hedef yok.',
  'Achieved': 'Gerçekleşti',
  'goal': 'hedefi',
  'I want to…': 'İstiyorum ki…',
  'Health': 'Sağlık', 'Career': 'Kariyer', 'Travel': 'Seyahat', 'Love': 'Sevgi',
  'Growth': 'Gelişim', 'Home': 'Ev', 'Money': 'Para', 'Fun': 'Eğlence',
  'Vision board': 'Hayal panosu',
  'Free writing': 'Serbest yazı',
  'Weekly planner': 'Haftalık plan',
  'To-do checklist': 'Yapılacaklar listesi',
  'Use': 'Kullan',
  'Use colour': 'Renk kullan',
  'day': 'gün',
  'item': 'madde',
  'note': 'not',
  'Template title': 'Şablon başlığı',
  'Add area': 'Alan ekle',
  'Remove area': 'Alanı kaldır',
  'Little notes': 'Küçük notluk',
  'Add little notes': 'Küçük notluk ekle',
  'Add an area to this page': 'Sayfaya alan ekle',
  'A page holds one area; a new one replaces the old one.': 'Bir sayfada tek alan olur; yenisi eskisinin yerine geçer.',
  'Tick off your habits day by day': 'Alışkanlıklarını gün gün işaretle',
  'Colour and mark how you feel each day': 'Her gün nasıl hissettiğini renkle işaretle',
  'Plan your week day by day': 'Haftanı gün gün planla',
  'A checklist of things to do': 'Yapılacaklar için işaretlenebilir liste',
  'Pin your goals on a board': 'Hedeflerini bir panoya iğnele',
  'Short happy notes at the bottom of the page': 'Sayfanın altına küçük mutluluk notları',
  'Card background': 'Kart zemini',
  'Width': 'Genişlik',
  'Height': 'Yükseklik',
  'Left': 'Sol',
  'Top': 'Üst',
  'Reset position': 'Konumu sıfırla',
  'Writing style': 'Yazı stili',
  'Handwritten': 'El yazısı',
  'Artistic ink': 'Sanatsal mürekkep',
  'Classic serif': 'Klasik serif',
  'Clean sans': 'Sade sans',
  'Typewriter': 'Daktilo',
  'Size': 'Boyut',
  'Move earlier': 'Öne al',
  'Move later': 'Sona al',
  'Page order': 'Sayfa sırası',
  'Drag a page to move it, or use the arrows.': 'Taşımak için sayfayı sürükle ya da okları kullan.',
  'Add text': 'Metin ekle',
  'Edit text': 'Metni düzenle',
  'Remove text': 'Metni sil',
  'Free text': 'Serbest metin',
  'Encrypted files are waiting for cleanup': 'Şifreli dosyalar temizlenmeyi bekliyor',
  'A deleted journal still has encrypted files in storage. Retry cleanup to release that space.': 'Silinen bir defterin şifreli dosyaları depolamada kaldı. Bu alanı boşaltmak için temizlemeyi yeniden dene.',
  'Retry cleanup': 'Temizlemeyi yeniden dene',
  'Retrying…': 'Yeniden deneniyor…',
  'Reading mode': 'Okuma modu',
  'Back to editing': 'Düzenlemeye dön',
  'Share page as image': 'Sayfayı görsel olarak paylaş',
  'A page from my Scraply journal': 'Scraply defterimden bir sayfa',
  'The page could not be exported.': 'Sayfa dışa aktarılamadı.',
  'Lock template': 'Şablonu sabitle',
  'Unlock template': 'Şablonun sabitlemesini kaldır',
  'Draw': 'Çiz',
  'Undo': 'Geri al',
  'Erase all': 'Tüm çizimleri sil',
  'Fine liner': 'İnce uçlu kalem',
  'Pencil': 'Kurşun kalem',
  'Highlighter': 'Fosforlu kalem',
  'Brush': 'Fırça',
  'Eraser': 'Silgi',
  'Erase the whole drawing on this page? You can undo this right after.': 'Bu sayfadaki tüm çizim silinsin mi? Hemen ardından geri alabilirsin.',
  'This drawing is too large to save. Keep this page open and simplify the drawing.': 'Bu çizim kaydedilemeyecek kadar büyük. Bu sayfayı açık tut ve çizimi sadeleştir.',
  'Saved': 'Kaydedildi',
  'Saving…': 'Kaydediliyor…',
  'Offline: changes are safe on this phone': 'Çevrimdışı: değişiklikler bu telefonda güvende',
  'Not saved': 'Kaydedilmedi',
  'Uploading photos': 'Fotoğraflar yükleniyor',
  'Today, I want to remember…': 'Bugün hatırlamak istediğim…',
  'A fresh page…': 'Yeni bir sayfa…',
  'slow mornings': 'yavaş sabahlar',
  'good music': 'güzel müzik',
  'something sweet': 'tatlı bir şey',
  'Habit tracker': 'Alışkanlık takibi',
  'Mood tracker': 'Ruh hali takibi',
  'Weekly plan': 'Haftalık plan',
  'This page uses a layout that is edited on the web for now.':
      'Bu sayfa şimdilik webde düzenlenen bir yerleşim kullanıyor.',
  'Remove photo': 'Fotoğrafı kaldır',
  'Frame': 'Çerçeve',
  'Write': 'Yaz',
  'Smaller': 'Küçült',
  'Larger': 'Büyüt',
  'Page settings: title, paper, design': 'Sayfa ayarları: başlık, kâğıt, tasarım',
  'Write on the page…': 'Sayfaya yaz…',
  'Degrees': 'Derece',
  'Straighten': 'Düzelt',
  'Shape': 'Biçim',
  'No frame': 'Çerçevesiz',
  'Instant photo': 'Anında fotoğraf',
  'Thin white': 'İnce beyaz',
  'Taped': 'Bantlı',
  'Film': 'Film',
  'Original': 'Orijinal',
  'Soft corners': 'Yumuşak köşe',
  'Round': 'Yuvarlak',
  'Wavy': 'Dalgalı',
  'Remove sticker': 'Çıkartmayı kaldır',
  'Photo could not be opened': 'Fotoğraf açılamadı',
  'Cloud sync could not finish. Your local draft is safe.': 'Bulut eşitlemesi tamamlanamadı. Yerel taslağın güvende.',
  'Journal': 'Defter',
  'Something went wrong. Check your connection and try again.':
      'Bir şeyler ters gitti. Bağlantını kontrol edip yeniden dene.',
  'Done': 'Bitti',
  // Onboarding
  'Skip': 'Atla',
  'Next': 'İleri',
  'Back': 'Geri',
  'I already have an account': 'Zaten hesabım var',
  'Your memories, on paper again': 'Anıların yeniden kâğıtta',
  'A digital bullet journal that feels like real paper, with pages, washi tape and covers you choose.':
      'Gerçek kâğıt hissi veren dijital bir bullet journal: sayfalar, washi bantlar ve senin seçtiğin kapaklar.',
  'Pin photos, stickers and little joys': 'Fotoğraf, çıkartma ve küçük mutluluklar',
  'Add photos and stickers, pick a template for your day and keep a list of the little joys.':
      'Fotoğraf ve çıkartma ekle, gününe uygun bir şablon seç, küçük mutluluklarını not et.',
  'Dream it, then pin it': 'Hayal et, panoya iğnele',
  'Build a vision board with goal cards, collage layouts and affirmations on a cork board.':
      'Hedef kartları, kolaj düzenleri ve olumlamalarla mantar panoda kendi vision board\'unu oluştur.',
  'Only you can read it': 'Sadece sen okuyabilirsin',
  'Every page is encrypted on your device before it is saved. One account on web and mobile.':
      'Her sayfa kaydedilmeden önce cihazında şifrelenir. Web ve mobilde tek hesap.',
  'Step {current} of {total}': 'Adım {current} / {total}',
};
