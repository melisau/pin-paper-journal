# Releasing the Android app on Google Play

Package name: **com.scraply.app** (fixed forever once uploaded).
Version: `version:` in `pubspec.yaml`, `name+code`, e.g. `1.0.0+1`. Raise the
number after `+` for every upload; Play rejects a code it has already seen.

## 1. Create the upload key (once, on your computer)

```sh
keytool -genkey -v -keystore ~/pin-paper-upload.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias upload
```

Keep the `.jks` file and both passwords somewhere safe (a password manager).
Never commit them. If the key is lost, Play support can reset it because Play
App Signing holds the real signing key.

Then create `mobile/android/key.properties` (already git-ignored):

```properties
storePassword=<keystore password>
keyPassword=<key password>
keyAlias=upload
storeFile=/Users/<you>/pin-paper-upload.jks
```

## 2. Build the bundle

```sh
cd mobile
SUPABASE_URL=https://<project>.supabase.co \
SUPABASE_PUBLISHABLE_KEY=<publishable key> \
./tool/build_release.sh
```

Use the same values as the web app. Only the publishable key goes in the app;
the script refuses a secret / service-role key. The bundle is written to
`build/app/outputs/bundle/release/app-release.aab`.

CI also builds an unsigned-for-Play (debug-signed) bundle on every pull
request to prove the release build compiles; that one cannot be uploaded.

## 3. Play Console checklist (internal testing)

1. Create app → name "Scraply", app, free.
2. Testing → Internal testing → create release → keep **Play App Signing**
   on → upload `app-release.aab`.
3. Add testers (email list or Google Group) and share the opt-in link.
4. App content: privacy policy URL (`https://<your-site>/privacy`, **draft text: review and fill in the contact email and hosting region first**), account deletion URL (`https://<your-site>/account/delete`, Data safety → "Delete account URL"), data safety, content rating, target
   audience, ads (none).
5. Store listing: short and full description, `assets/branding/play-store-icon-512.png`,
   a 1024×500 feature graphic and phone screenshots (`flutter test --update-goldens tool/screens`).

New personal developer accounts must run a closed test with at least 12
testers for 14 days before applying for production. Internal testing has no
such requirement.

## Icons

`python3 mobile/tool/make_icons.py` (from the repo root) writes the Android,
iOS and web (`app/icon.png`, `app/apple-icon.png`, `app/favicon.ico`) sizes from
the masters in `mobile/tool/icon-src/`. The site header uses the same shape as an
SVG in `components/brand-mark.tsx`; change both together.
