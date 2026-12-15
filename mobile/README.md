# Scraply mobile (Flutter)

The Android and iOS app for Scraply. It uses the **same Supabase project,
the same account and the same end-to-end encryption** as the web app, so a
journal written on the phone opens on the web and the other way round.

Read [SHARED_CONTRACT.md](SHARED_CONTRACT.md) before changing data, crypto or
sync code: it lists every rule both clients must follow.

## Run

```sh
cd mobile
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

Use the same values as the web app's `NEXT_PUBLIC_SUPABASE_URL` and
`NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Nothing secret is committed; only the
publishable key ships in the app. Optional:
`--dart-define=AUTH_REDIRECT_URL=https://<web app>/auth/callback` for
password-reset emails. Sign-up confirmation links open the app through
`com.scraply.app://auth-callback` (must be in Supabase Redirect URLs).

## Test

```sh
flutter analyze
flutter test                       # unit, widget and crypto compatibility tests
flutter test --update-goldens tool/screens   # phone screenshots → tool/screens/out
```

`test/crypto_compat_test.dart` decrypts fixtures written by the web's
`lib/crypto.ts` (`tool/make_web_fixtures.mjs`) and, when Node 22+ is
installed, has `lib/crypto.ts` decrypt values written by Dart
(`tool/verify_dart_fixtures.mjs`). Regenerate the web fixtures after any
change to `lib/crypto.ts`:

```sh
node --experimental-strip-types tool/make_web_fixtures.mjs
```

## Layout

```
lib/
  crypto/journal_crypto.dart   port of lib/crypto.ts (AES-GCM, PBKDF2, key wraps)
  data/                        Supabase repositories, page model, local encrypted store
  state/                       session (auth + keys + prefs) and open-journal controller
  features/                    auth, library, journal page, settings screens
  core/theme/                  tokens.dart mirrors app/styles/tokens.css + themes.css
  core/l10n.dart               English / Turkish strings
```

## What works

- Sign in, sign up, unlock, recovery code (shown once on first key setup,
  with a save step), recovery-code password reset, forgot-password email,
  new recovery code from Settings and the "I don't have my recovery code"
  fresh start (SHARED_CONTRACT §3.1). Key bundle is shared with the web.
- Master key kept in Keychain / Keystore; high-security mode asks every time.
- Journal library with covers, create, rename, delete (with Storage cleanup),
  storage use against the 250 MB allowance.
- Pages: swipe between pages, add / delete pages, edit title, note, little
  joys, to-do template, paper and ink colour; move, resize, rotate and remove
  photos and stickers.
- Page dates: change a page's day (writing panel or Edit page) or add a page
  for an earlier day from the menu. Any day from 1900 up to one year ahead;
  stored as the usual `YYYY-MM-DD` pageDate inside the encrypted payload.
- Photos: picked from the gallery, resized to 1600 px WebP (JPEG on iOS),
  2 MB limit, kept encrypted on the phone until uploaded, encrypted with the
  journal key, ciphertext cached on disk.
- Sync: autosave one second after an edit through one queue, revision check
  (`sync_encrypted_pages`), encrypted offline draft, conflict screen with
  "keep both" (re-encrypts into a new journal) or "discard my draft".
- Unknown page fields (for example new web templates) round-trip untouched.

## Not done yet

- Drawing with a pen (existing drawings are shown, not editable).
- Habit, mood and weekly templates (shown as a card that says to edit on web),
  free text boxes cannot be added yet, washi tape is drawn as a plain strip.
- Handwritten / ink fonts: the web's fonts are not bundled yet.
- Page reorder, reading mode, page export.
- Retry of pending journal asset cleanup from the library.
- Deep link for email confirmation inside the app (the web callback is used).
- App icons, store metadata, release signing; not run on a real device yet.
