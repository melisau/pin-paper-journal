# Scraply — Öncelikli görev listesi
İlk sürüm: 15 Ekim 2026 · Son güncelleme: 5 Aralık 2026

Güncelleme notu (5 Aralık 2026): G04, G06, G07 ve G13 main dalındaki koda göre kapatıldı. Yeni işler G23'ten itibaren numaralandı; Play Console'da elle yapılacak adımlar en sondaki "Senin yapacakların" bölümünde. Ölçüm altyapısı perf/ klasöründe (bkz. perf/README.md).

## Biten işler

- [x] Editör parçalara ayrıldı ve hızlandı (PR #1)
- [x] Profesyonel tasarım ve tasarım tokenları eklendi (PR #2)
- [x] Dil ve tema seçimi girişe taşındı (PR #3)
- [x] Hayal panosu eklendi, araç çubuğu taşması düzeldi (PR #4)
- [x] Flutter mobil uygulamanın ilk sürümü hazır (PR #5)
- [x] Hız testi altyapısı ve CI bütçeleri eklendi (PR #6)
- [x] Mobil hız senaryoları örnek veriyle girişli çalışıyor; CI'daki Node 20 ve kullanılmayan değişken uyarıları temizlendi (PR #7)

Kapsam: yerel kaynak kodu, test yapılandırması, migration dosyaları ve mevcut yayın raporları. Canlı GitHub dalı/CI, deployment, Supabase ayarları ve gerçek telefonlar bu incelemede kontrol edilmedi. “Kodda görüldü” maddeleri kaynak kodu bulgusudur; olası yarış koşulları ayrıca yeniden üretilmelidir. Bu dosya görev planıdır, uygulama düzeltmesi değildir.

Doğrulama: 26 test dosyasında 97 test geçti. Üç sıralı Supabase migration denetimi geçti. İlk test koşusu Windows sandbox geçici dosya ENOENT hatasıyla kesildi; sandbox dışındaki tekrar başarılı oldu. Bu incelemede yeni production build veya mobil E2E koşulmadı.

Mevcut özellikler: hesaplı kullanımda şifreli sayfa/medya ve bulut taslakları; parolalı normal yedek; 1600 px / 0.78 fotoğraf sıkıştırması; 2 MB sıkıştırılmış fotoğraf sınırı; 250 MB Storage kota politikası; görünür sayfa medyası yükleme; şifreli IndexedDB medya önbelleği; Türkçe/İngilizce; açık/koyu tema; okuma modu. Bunların canlı ortamda çalıştığı ayrıca doğrulanmalı.

## P0 — Kullanıcı verisi ve yayın güvenliği

- [ ] G01 — İki cihaz/sekme arasında kayıt çakışmasını çöz.
  Güncelleme (15 Ekim 2026): kod, yerel doğrulama ve canlı 004 migration'ı tamamlandı. Supabase journal projesinde atomik sürüm kontrolü, eski RPC'nin kaldırılması, anon fonksiyon izninin kapatılması ve Storage koruması doğrulandı. Çakışan taslaklar sekme bazlı şifreli saklanıyor ve ayrı defter olarak kurtarılabiliyor. Gerçek cihazlarla canlı A/B provası beklediği için kutu henüz kapatılmadı. Kullanılmayan medya normal kayıtta silinmez; güvenli temizlik tasarlanana kadar kota tüketir. Ayrıntılar: SYNC_CONFLICT_ROLLOUT.md.
  Kanıt: supabase/migrations/002_sync_encrypted_pages.sql tüm sayfa listesini yazar, listede olmayan sayfaları siler; istemcinin beklediği sürüm kontrol edilmiyor. lib/asset-repository.ts referans dışı dosyaları temizliyor.
  Tamamlanma: eski sürümden kayıt reddedilir veya kullanıcıya çakışma çözümü sunulur. A/B cihaz senaryosunda metin, yeni sayfa ve fotoğraflar korunur; temizlik diğer işlemin dosyalarını silemez.

- [ ] G02 — Defter değiştirirken eski asenkron işlemleri ayır.
  Kanıt: components/journal-app.tsx openBook ve queueCloudSync. Eşitleme sonuçları yalnızca syncRequest ile süzülüyor; aktif defter kimliğiyle ayrıca korunmuyor. openBook yüklemeleri için de güncellik kontrolü gerekiyor.
  Tamamlanma: yavaş ağda A defterini kaydedip B'yi açınca A'nın geç yanıtı B'nin görünümünü, fotoğraf referansını veya kayıt durumunu değiştirmez.

- [x] G03 — Yedeğin eksiksizliğini garanti et.
  Kanıt: lib/cloud-backup.ts makeCloudBackup buluttaki sayfaları okur; bekleyen yerel taslakları bu fonksiyonda birleştirmez. lib/page-repository.ts medya yükleme hatasını sayfa üzerinde tutabilir; portablePage boş kaynağı kabul eder.
  Durum (6 Aralık 2026): tamamlandı. makeCloudBackup bekleyen yerel taslağı (pendingSync) buluttaki sayfaların yerine alır; açılamayan fotoğraf/çizim varsa yedek hata verir, sessizce başarılı sayılmaz. Testler: tests/cloud-backup.test.ts.
  Tamamlanma: bekleyen çevrimdışı değişiklikler de yedeklenir. Eksik fotoğraf/çizim açıkça bildirilir; eksik yedek sessizce başarılı sayılmaz. Boş test hesabına geri yüklemede içerik ve medya eşleşir.

- [x] G04 — Defter silmeyi yarıda kalmaya dayanıklı yap.
  Kanıt: lib/journal-repository.ts deleteEncryptedJournal önce Storage dosyalarını, sonra defter kaydını siler.
  Tamamlanma: ikinci adım başarısız olduğunda yaşayan defter bozuk fotoğraflarla kalmaz. Silme işaretleme/yeniden deneme ve tercihen çöp kutusu uygulanır.
  Durum (5 Aralık 2026): tamamlandı. supabase/migrations/007_atomic_journal_deletion.sql defter kaydını silip Storage yollarını aynı işlemde temizlik kuyruğuna alıyor; dosyalar sonra siliniyor. Çöp kutusu ayrı bir iyileştirme olarak kaldı.

- [ ] G05 — Canlı staging ortamında iki hesaplı veri ayrımını doğrula.
  Durum: politika kodu var; canlı sonuç bu incelemede doğrulanmadı.
  Tamamlanma: A/B hesaplarıyla journals, pages, encrypted_assets, user_key_bundles ve Storage için doğrudan okuma/yazma/silme denemeleri geçer. Anonim istekler engellenir; tokenlar rapora yazılmaz.

- [x] G06 — Üretim CSP politikasını güçlendir.
  Kanıt: next.config.ts üretimde script-src için unsafe-inline içeriyor; app/layout.tsx tema başlangıç betiği kullanıyor.
  Tamamlanma: Next.js betikleri ve tema başlangıcıyla uyumlu nonce/hash yaklaşımı değerlendirilip uygulanır; gerçek HTTPS yanıtında başlıklar ve XSS denemeleri doğrulanır.
  Durum (5 Aralık 2026): kodda tamamlandı. proxy.ts her istek için nonce üretiyor, lib/content-security-policy.ts üretimde unsafe-inline kullanmıyor, tema betiği nonce ile çalışıyor. Canlı HTTPS yanıtında başlık kontrolü yayın öncesi bir kez yapılmalı.

- [x] G07 — Eski yerel içerik ve geçiş yedeği için gizlilik açığını kapat.
  Kanıt: /preview yerel modda açık JSON saklar; lib/local-migration.ts downloadMigrationBackup parolasız JSON indirir. Normal yedek alma akışı zaten parolalıdır.
  Tamamlanma: geçiş yedeği parolalı olur. Eski yerel kopyalar için doğrulanmış bulut aktarımından sonra güvenli saklama/kaldırma seçeneği sunulur. /preview üretimde açık bırakılmaz.
  Durum (5 Aralık 2026): tamamlandı. downloadMigrationBackup artık parola alıp encryptBackup ile şifreliyor; /preview yalnızca geliştirmede veya ENABLE_E2E_PREVIEW=1 iken açılıyor.

## P1 — Güvenilir kayıt, kurtarma ve yayın

- [ ] G08 — Yerelden buluta geçişte bütün sayfa alanlarını koru.
  Kanıt: lib/local-migration.ts normalizePage yeni alanların tamamını taşımıyor; örneğin şablon, tracker maddeleri, haftalık notlar ve liste kartı özelleştirmeleri eksik.
  Tamamlanma: tüm PageData alanları geçişten önce/sonra karşılaştırılır; özel kartlar ve şablonlar kaybolmaz.

- [ ] G09 — Mobil sekme kapanması ve uygulamanın arka plana gitmesinde son değişiklikleri koru.
  Kanıt: components/journal-app.tsx pagehide sırasında şifreli taslak için asenkron iş başlatıyor; tarayıcı kapanışında tamamlanma garantisi yok.
  Tamamlanma: visibilitychange ve kayıt sırası gözden geçirilir; son yazı ve fotoğraf, sekme zorla kapatılıp açıldığında beklenen şekilde korunur.

- [ ] G10 — Depolama kotasını eşzamanlı yüklemelerle sınayarak sağlamlaştır.
  Güncelleme (22 Ekim 2026): 003 ve 005 canlıya uygulandı. Yeni çizimler 1600 px / 512 KiB sınırında şifreli sayfa içinde güncelleniyor; çizim başına ayrı Storage PNG yüklenmiyor. 250 MiB kota sayfa verisi + dosya toplamını kapsıyor. Sayfa kaydı ve Storage son metadata güncellemesi aynı hesap kilidini kullanıyor; kotayı aşan kayıt revision ile birlikte geri alınıyor. Yerel PostgreSQL kota/rollback testleri ve canlı şema/izin kontrolleri geçti. Gerçek paralel HTTP yükleme provası ve tarihî dosyalar için güvenli temizlik planı bekliyor.
  Kanıt: 003_storage_quota.sql mevcut toplam + yeni dosya boyutu kontrolü yapıyor; kullanıcı başına rezervasyon/kilitleme görünmüyor.
  Tamamlanma: 250 MB sınırına yaklaşırken paralel yüklemeler ve eksik boyut metadatası denenir. Aşım yolu bulunursa sunucuda atomik kontrol eklenir; kullanıcıya açık kota mesajı verilir.

- [ ] G11 — Gerçek hesapla giriş, çıkış, yüksek güvenlik ve kurtarma provası yap.
  Tamamlanma: Android/iPhone ve masaüstünde yeniden giriş, oturum süresi dolması, parola sıfırlama, yanlış/kayıp kurtarma kodu ve IndexedDB kullanılamaması denenir. Çıkışta anahtarlar temizlenir; yüksek güvenlik modunda kalıcı anahtar bulunmaz.
  Not: tarayıcı tarafındaki şifreleme, uygulama açıkken çalışan kötü amaçlı kodu tek başına engelleyemez; güvenlik iddiaları buna göre yazılır.

- [ ] G12 — Gerçek telefon testlerini tamamla ve tarayıcı kapsamını genişlet.
  Kanıt: playwright.config.ts üç mobil boyut kullanıyor; mevcut E2E kapsamı Chromium ağırlıklı. Gerçek cihaz sonuçları RELEASE_READINESS.md içinde bekliyor.
  Not (5 Aralık 2026): Safari ve gerçek cihazlarda E2E testleri sıradaki kod işlerinden biri. Flutter uygulamasının gerçek telefonda denenmesi G25'te.
  Tamamlanma: Redmi Note 13 Pro ve bir iPhone/Safari üzerinde kayıt, klavye, çizim, görsel, çekmece, tema ve okuma modu senaryoları raporlanır; WebKit kapsamı eklenir.

- [x] G13 — Güncel tema değişikliklerini commit/push ve CI sonucuyla tamamla.
  Kanıt: bu incelemede app/layout.tsx ve components/language-switcher.tsx değişmiş; tema CSS/TSX/test dosyaları Git'te izlenmiyor. Yerel son commit 077e4c0. Uzak depo ayrıca doğrulanmadı.
  Tamamlanma: ilgili değişiklikler gözden geçirilip kaydedilir, yetkilendirilen push sonrası aynı commit'in CI ve deployment sonucu doğrulanır. Üretilen geçici dosyalar ayıklanır.
  Durum (5 Aralık 2026): tamamlandı. Tema dosyaları ve language-switcher Git'te izleniyor; CI takibi G23'te sürüyor.

- [ ] G14 — CI güvenlik ve tema testlerini tamamla.
  Güncel tarama notu (15 Ekim 2026): npm audit --omit=dev mevcut Next.js, sharp ve source-map-js bağımlılıklarında toplam 1 kritik/2 yüksek uyarı bildirdi. Bu G01 değişikliğinde sürümler yükseltilmedi; yayın öncesi bağımlılık güncellemesi ve regresyon doğrulaması gerekli.
  Durum (6 Aralık 2026): npm audit bulguları (Next.js 16.5.0 ve sharp/source-map-js) giderildi, audit 0 açık. Next 16.5.0 Turbopack ile postcss.config.mjs'i bulamadığı için postcss.config.cjs kullanıldı.
  Güncelleme (6 Aralık 2026): .github/workflows/security.yml eklendi (npm audit --audit-level=high ve CodeQL; her PR'da ve haftalık). Ücretsiz taramalar. verify-themes yerine e2e/theme.spec.ts yazıldı (sabit renk değil ilişki kontrolü: koyu açıktan koyu, seçim yenilemede kalıyor, kağıt rengi değişmiyor, yatay taşma yok); mobile-e2e işinde çalışıyor, eski script silindi.
  Kanıt: .github/workflows/ci.yml kalite ve mobil E2E işlerini içeriyor; bağımlılık/gizli anahtar taraması ayrı iş olarak görünmüyor. scripts/verify-themes.mjs CI'a bağlı değil. lib/journal-layout.test.ts mevcut Vitest tests/** filtresinin dışında.
  Durum (6 Aralık 2026): koordinat testi (journal-layout) tests/ altına taşındı ve artık npm test içinde çalışıyor. Güvenlik taramaları ve verify-themes CI'a bağlama hâlâ açık.
  Tamamlanma: güvenlik taramaları eklenir; tema ve koordinat testleri CI'a dahil edilir. GitHub dal koruması ve istenen iki kişilik yayın onayı ayrıca kontrol edilir.

- [ ] G15 — Geri yükleme ve bağımsız güvenlik denetimini tamamla.
  Tamamlanma: test verisiyle veritabanı/Storage geri yükleme provası, kurtarma yönergesi ve bağımsız inceleme raporu bulunur. Açık kritik/yüksek bulgular kapatılır. Mevcut SECURITY_AUDIT_PLAN.md kapsamı esas alınır.

## P2 — Ürün kalitesi ve sürdürülebilirlik

- [ ] G16 — Sayfa dışa aktarmayı kullanıcı beklentisine uygun hale getir.
  Kanıt: lib/page-export.ts şifresiz .journal.json üretir; PNG/PDF üretmez. Blob medya referansları başka cihazda taşınabilir değildir.
  Tamamlanma: PNG/PDF paylaşımı ve taşınabilir veri dışa aktarma ayrı seçenekler olur. Şifresiz içerik dışarı çıkarken kullanıcı bunu açıkça görür; görseller dosyaya dahil edilir.

- [x] G17 — Dil değişiminin kullanıcı içeriğine dokunmasını önle.
  Kanıt: components/journal-app.tsx kullanıcı başlığı, not ve kart metinlerini de t(...) üzerinden gösteriyor. Sözlükle birebir eşleşen kullanıcı metni dil değişince farklı görünebilir.
  Durum (6 Aralık 2026): tamamlandı. lib/default-content.ts: yalnızca uygulamanın kendi yazdığı başlangıç metinleri (Today, little joys vb.) çevrilir; kullanıcı metni olduğu gibi gösterilir. Bilinen sınır: kullanıcı bu başlangıç metinlerinden birini birebir yazarsa o da çevrilir. Test: tests/default-content.test.ts.
  Tamamlanma: yalnızca arayüz ve açıkça işaretlenmiş varsayılan metinler çevrilir. Kullanıcı metni korunur; hata mesajlarının Türkçe karşılıkları tamamlanır.

- [ ] G18 — Koyu tema ve erişilebilirliği bütün pencerelerde tamamla.
  Güncelleme (6 Aralık 2026): kapak seçici ve kurtarma kodu penceresi artık DialogSection kullanıyor: odak pencereye girer, Tab içeride kalır, Escape kapatır, odak açan düğmeye döner (tests/dialog-focus.test.tsx). Kapak penceresi dokunma alanları dokunmatik ekranda 44px (tests/touch-targets.test.ts). Koyu tema kontrast denetimi (Playwright ile hesaplanan renk oranları, kütüphane/editör/giriş): arayüzde tek gerçek ihlal 'Clear unlocked decorations' düğmesiydi (3.3:1), düzeltildi (tests/dark-contrast.test.ts). Kalanlar kağıt içeriği (açık krem kağıt, kullanıcı seçimi) ve süs simgesi; bilerek bırakıldı. Hata ve kurtarma ekranı elle gözden geçirilmedi.
  Kanıt: app/themes.css genel tema içeriyor; kapak seçim penceresinin app/globals.css içindeki sabit renkleri ayrıca tema uyarlaması gerektiriyor. Kapak penceresinde Escape/fokus yönetimi görünmüyor.
  Tamamlanma: kapak seçici, hatalar ve kurtarma ekranı iki temada okunur. Klavye odağı pencere içinde kalır, Escape kapatır, kapanınca odağı geri verir; mobil dokunma alanları kontrol edilir.

- [x] G19 — Tracker ve planner şablonlarına sabitleme ekle.
  Kanıt: Photo, Sticker, FreeText ve liste kartında kilit alanı var; PageData içinde şablon kilidi görünmüyor.
  Durum (6 Aralık 2026): web tarafı tamamlandı. PageData.templateLocked (migration yok, sayfa şifreli JSON içinde); Kağıt araçlarında 'Şablonu sabitle' düğmesi; kilitliyken şablon sürüklenmez. Mobil uygulama bilinmeyen alanları koruduğu için kilidi bozmaz; mobilde kilit düğmesi henüz yok.
  Tamamlanma: habit/mood/weekly/todo alanları da kilitlenip açılır; tercih yeniden açılışta ve bulut kaydında korunur.

- [ ] G20 — Büyük defter ve fotoğraflı yedeklerde performansı ölç ve iyileştir.
  Kanıt: sayfalar açılışta topluca çekilip çözülüyor; her sync tüm sayfaları yeniden şifreliyor; büyük bulut yedeği tüm medya/base64 içeriğini bellekte topluyor.
  Not (5 Aralık 2026): ilk adım "kayıtta yalnızca değişen sayfaları göndermek"; yeni bir veritabanı migration'ı gerektiriyor. Ölçümler G24'teki raporla takip edilir.
  Tamamlanma: 100–500 sayfa ve kotaya yakın medya ile düşük bellekli telefon testi yapılır. Değişen sayfaları kaydetme, sayfalama ve parça parça yedekleme uygulanır; yükleme süresi/bellek sonuçları kaydedilir.

- [ ] G21 — Hesap ve gizlilik yönetimi ekranını tamamla.
  Durum: kaynakta kullanıcıya yönelik kapsamlı hesap silme, kurtarma kodu yönetimi, tüm cihazlardan çıkış ve gizlilik açıklaması akışları görünmüyor.
  Not (5 Aralık 2026): Play yayını için hesap silme (web ve mobil) ve /privacy sayfası zorunlu; bunlar G28 ve G29 olarak öne alındı.
  Tamamlanma: hesap silme/veri temizleme, yüksek güvenlik ayarı ve kurtarma bilgileri anlaşılır bir ayarlar ekranından yönetilir; gizlilik ve kullanım metinleri ürünün gerçek davranışını açıklar.

- [ ] G22 — Operasyon, maliyet ve bakım planını tamamla.
  Kanıt: lib/error-monitoring.ts olayları yalnızca sessionStorage içinde saklıyor. Merkezi hata/uptime uyarısı ve Supabase Spend Cap ayarları burada doğrulanmadı. journal-app.tsx ve globals.css çok sayıda sorumluluk/sabit stil içeriyor; RELEASE_READINESS.md eski sayılar ve tamamlanmış taslak şifrelemesini tekrar görev olarak içeriyor.
  Tamamlanma: içerik içermeyen hata/erişilebilirlik uyarıları, Supabase harcama ve kullanım bildirimleri kurulur. Editör/kayıt/medya kodu ayrıştırılır, tema tokenları yaygınlaştırılır, README ve yayın raporu güncellenir.

## P1 — Devam eden işler (Aralık 2026)

- [ ] G23 — CI'ı yeşile getir.
  Durum: PR #6 ve #7 birleşti. Node 20 ve kullanılmayan değişken uyarıları PR #7 ile temizlendi. main üzerindeki son koşuda quality geçti; mobile-e2e ve performance işlerinin sonucu takip ediliyor.
  Tamamlanma: main üzerinde quality, mobile-e2e ve performance işleri geçer. Mobil E2E kırmızı kalırsa düzeltilir.

- [ ] G24 — Web ve mobil için ilk hız ölçüm raporunu çıkar.
  Kanıt: perf/web, perf/mobile ve perf/budgets.json hazır; henüz yazılı bir sonuç raporu yok.
  Tamamlanma: masaüstü ve mobil web ile Flutter senaryolarının ilk ölçümleri bütçelerle birlikte raporlanır; G32–G35 bulguları bu raporla doğrulanır.

- [ ] G25 — Play Store yayınına hazırlık (kod tarafı).
  - [x] Paket adı com.scraply.app olarak ayarlandı.
  - [ ] Release imzası için key.properties okumasını Gradle'a ekle (dosya .gitignore'da, repoya girmez).
  - [ ] Uygulama ve site ikonlarını hazırla.
  - [x] Sürüm 1.0.0+1 (mobile/pubspec.yaml).
  - [ ] AAB derleme adımını (flutter build appbundle) ekle.
  - [ ] Uygulamayı gerçek bir telefonda dene.
  Tamamlanma: imzalı AAB üretilir ve gerçek telefonda giriş, defter açma, kayıt ve fotoğraf senaryoları geçer.

- [ ] G26 — Mobilde tanıtım (onboarding) ekranları.
- [ ] G27 — Webde açılış (landing) sayfası.

## P1 — Sıradaki kod işleri

- [ ] G28 — Mobilde ve webde hesap silme özelliği (Play kuralı; G21'in parçası).
  Tamamlanma: kullanıcı uygulama içinden ve web adresinden hesabını ve tüm verisini silebilir; Play Console'a girilecek bir silme adresi olur.
- [ ] G29 — Webde gizlilik politikası sayfası (/privacy).
  Tamamlanma: sayfa uygulamanın gerçek veri davranışını (şifreleme, Supabase, kota, silme) anlatır ve Play Console'a girilebilir.
- [ ] G30 — Mobilde kalemle çizim.
- [ ] G31 — Alışkanlık, ruh hali, haftalık ve hayal panosu şablonlarını mobilde düzenlenebilir yap.
- [ ] G32 — Mobilde el yazısı fontları ve sayfa sıralama.

Aynı listedeki diğer işler mevcut maddelere bağlandı: yalnızca değişen sayfaları kaydetmek G20, yedeğin kaydedilmemiş değişiklikleri alması G03, çeviri hatası G17, Safari ve gerçek cihaz E2E G12.

## P2 — Hız testi bulguları (5 Aralık 2026)

- [ ] G33 — Fotoğraf yükleme mobil webde arayüzü 1,8 saniyeye kadar donduruyor.
  Tamamlanma: sıkıştırma ve şifreleme ana iş parçacığının dışına (Web Worker / OffscreenCanvas) taşınır; yükleme sırasında arayüz akıcı kalır ve perf bütçesine girer.
- [ ] G34 — Kütüphane sayfası bütün editör paketini indiriyor.
  Tamamlanma: editör kodu dinamik içe aktarmayla ayrılır; kütüphane sayfasının JS boyutu ölçülür ve bütçeye eklenir.
- [x] G35 — Raf görseli 560 KB (public/library-shelf.png); WebP'ye çevrilmeli.
  Tamamlanma: WebP (gerekirse PNG yedekli) kullanılır ve boyut belirgin şekilde düşer. public/covers altındaki 0,5–1,4 MB'lık kapak PNG'leri de aynı şekilde ele alınabilir.
- [ ] G36 — Sticker sürükleme E2E testi ara sıra kırmızı oluyor (flaky).
  Tamamlanma: nedeni bulunur (zamanlama/animasyon beklemesi) ve test art arda 20 koşuda kararlı geçer. Test atlanarak veya devre dışı bırakılarak kapatılmaz.

## Senin yapacakların (Play Console)

- [ ] Y01 — Uygulamayı oluştur; Play App Signing açık kalsın.
- [ ] Y02 — Release imza anahtarını kendi bilgisayarında üret (adımlar G25 ile birlikte yazılacak).
- [ ] Y03 — Gizlilik politikası (G29) ve hesap silme (G28) adreslerini gir.
- [ ] Y04 — Veri güvenliği formu, içerik derecelendirmesi, yaş grubu ve kategori.
- [ ] Y05 — Mağaza kaydı: açıklama, ekran görüntüleri, 512 px ikon ve 1024×500 tanıtım görseli.
- [ ] Y06 — Test kullanıcılarını ekle; herkese açık yayın için 12 kişi 14 gün kapalı testte kalmalı.

Önerilen sıra: G23 → G28 + G29 → G25 → G33/G34. Veri güvenliği tarafında G01 → G02 → G03 → G08 sürüyor. Canlı ortam yetkisi gerektiren G05/G10/G11 görevleri staging ortamında ayrı doğrulama olarak yürütülür.

- [x] G30 — Giriş yapılmamış (yerel) modda büyük fotoğraf/çizimler localStorage yerine IndexedDB'de tutulur (lib/local-media-store.ts). 6 Aralık 2026: tamamlandı; yedek, taşıma ve açma yolları referansları çözer. Test: tests/local-media-store.test.ts.

- [x] G30 — Giriş yapılmamış (yerel) modda büyük fotoğraf/çizimler localStorage yerine IndexedDB'de tutulur (lib/local-media-store.ts). 6 Aralık 2026: tamamlandı; yedek, taşıma ve açma yolları referansları çözer. Test: tests/local-media-store.test.ts.
