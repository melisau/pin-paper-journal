# Scraply: yükleme anahtarı oluşturma ve imzalı AAB üretme (Türkçe adım adım)

Bu adımları **kendi bilgisayarında** yap. Şifreleri hiçbir yere (GitHub, sohbet, e-posta) yazma. Bilgisayarında Flutter ve Java (JDK 17 veya üstü) kurulu olmalı.

Kontrol et (terminal / PowerShell):

```sh
flutter --version
java -version
keytool -help
```

`keytool` bulunamazsa JDK'nın `bin` klasörünü PATH'e ekle ya da Android Studio'nun JDK'sını kullan (`<Android Studio>/jbr/bin/keytool`).

## 1. Yükleme anahtarını oluştur (bir kez)

macOS / Linux:

```sh
keytool -genkey -v -keystore ~/scraply-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Windows (PowerShell):

```powershell
keytool -genkey -v -keystore $env:USERPROFILE\scraply-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Sorulanlar:
- **Keystore şifresi**: güçlü bir şifre seç, parola yöneticine kaydet.
- Ad, kuruluş vb.: istediğini yaz (herkese açık olmaz, boş bırakabilirsin).
- **Key şifresi**: Enter'a basarsan keystore şifresiyle aynı olur (en kolayı bu).

`.jks` dosyasını yedekle (parola yöneticisi veya şifreli bir yer). Kaybedersen Play Console'dan yükleme anahtarı sıfırlatabilirsin ama uğraştırır. Bu dosyayı **asla** GitHub'a koyma (`.gitignore` zaten engelliyor).

## 2. `key.properties` dosyasını oluştur

Depo klasöründe `mobile/android/key.properties` adlı yeni bir dosya aç (Git bunu görmez):

```properties
storePassword=<keystore şifresi>
keyPassword=<key şifresi>
keyAlias=upload
storeFile=/Users/<kullanıcı>/scraply-upload.jks
```

Windows'ta `storeFile` için eğik çizgi kullan: `storeFile=C:/Users/<kullanıcı>/scraply-upload.jks`.

## 3. Supabase değerlerini hazırla

Web uygulamasındakiyle aynı iki değer lazım:
- `SUPABASE_URL`: Vercel'de proje ayarları → Environment Variables → `NEXT_PUBLIC_SUPABASE_URL` (ya da Supabase panelinde Project Settings → API).
- `SUPABASE_PUBLISHABLE_KEY`: aynı yerde `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. **Yalnızca "publishable" (anon) anahtar.** `service_role` / `sb_secret_...` anahtarını asla kullanma; betik bunu zaten reddeder.

## 4. AAB'yi üret

macOS / Linux:

```sh
cd mobile
SUPABASE_URL="https://<proje>.supabase.co" \
SUPABASE_PUBLISHABLE_KEY="<publishable anahtar>" \
./tool/build_release.sh
```

Windows (PowerShell, `mobile` klasöründe):

```powershell
$env:SUPABASE_URL="https://<proje>.supabase.co"
$env:SUPABASE_PUBLISHABLE_KEY="<publishable anahtar>"
bash tool/build_release.sh      # Git Bash / WSL gerekir
```

Bash yoksa şu tek komut aynı işi yapar (önce `flutter pub get`, `flutter analyze`, `flutter test` çalıştırmak iyi olur):

```powershell
flutter build appbundle --release --dart-define=SUPABASE_URL=$env:SUPABASE_URL --dart-define=SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY --obfuscate --split-debug-info=build/symbols
```

Bitince dosya burada: `mobile/build/app/outputs/bundle/release/app-release.aab`.
`mobile/build/symbols` klasörünü sakla (çökme raporlarını okumak için gerekir).

İlk build'de Flutter Android SDK lisanslarını isteyebilir: `flutter doctor --android-licenses` çalıştırıp hepsine `y` de.

## 5. Play Console'a yükle (iç test)

1. Play Console → uygulama oluştur → ad "Scraply", uygulama, ücretsiz.
2. Test → İç test → Yeni sürüm → **Play Uygulama İmzalama** açık kalsın → `app-release.aab` dosyasını yükle.
3. Test kullanıcılarını (e-posta listesi) ekle, davet bağlantısını paylaş.
4. Uygulama içeriği: gizlilik politikası `https://scraply.melisauyar.com/privacy` (metni yayından önce gözden geçir: iletişim e-postası ve barındırma bölgesi alanlarını doldur), hesap silme `https://scraply.melisauyar.com/account/delete`, veri güvenliği, içerik derecelendirme, hedef kitle, reklam yok. Hazır cevaplar: `mobile/store/compliance-answers.md`, mağaza metinleri: `mobile/store/listing.tr-TR.md`.
5. Yeni kişisel geliştirici hesapları için üretime çıkmadan önce 12 test kullanıcısıyla 14 gün kapalı test gerekir (iç testte bu yok).

## Sürüm numarası

`mobile/pubspec.yaml` içindeki `version: 1.0.0+1`: artı işaretinden sonraki sayıyı her yüklemede artır; Play, daha önce gördüğü sayıyı kabul etmez.

## Telefonda denemek (yüklemeden)

Telefonu USB ile bağla (geliştirici modu + USB hata ayıklama açık) ya da emülatör aç:

```sh
cd mobile
flutter run --dart-define=SUPABASE_URL=https://<proje>.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable anahtar>
```
