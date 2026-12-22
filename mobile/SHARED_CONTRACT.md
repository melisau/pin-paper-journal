# Scraply: shared web/mobile contract

The web app (Next.js, `lib/`) and the Flutter app (`mobile/`) talk to the same
Supabase project. One account, one set of keys, one data model. This file is
the rulebook both clients must follow. When a rule changes, change it here,
in the web code and in `mobile/lib/` in the same pull request.

Source of truth for each rule is named in brackets.

## 1. Backend

- Same Supabase project for both clients. Configuration is never committed:
  web reads `NEXT_PUBLIC_SUPABASE_URL` / `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`,
  mobile reads `--dart-define=SUPABASE_URL=… --dart-define=SUPABASE_PUBLISHABLE_KEY=…`.
  Only the publishable (anon) key ever ships in a client. Row Level Security
  does the access control. [supabase/migrations/001]
- Schema changes go only through `supabase/migrations/NNN_*.sql`. Mobile has no
  migrations of its own. A new migration must keep older clients working or
  fail them closed (as 004 did by dropping the old RPC).

## 2. Tables and RPCs a client uses

| What | How | Notes |
|---|---|---|
| Account key bundle | `user_key_bundles` select / insert / update / upsert | `wrapped_by_password`, `wrapped_by_recovery` (WrappedKey JSON). Recovery paths in §3.1 |
| Journal list | `journals` select `id, encrypted_metadata, wrapped_key_by_master` order by `created_at` | |
| Create journal | `journals` insert `owner_id, encrypted_metadata, wrapped_key_by_master` | |
| Rename / recover journal | `journals` update `encrypted_metadata` / `wrapped_key_by_master`, `updated_at` | other columns are not writable |
| Delete journal | RPC `delete_encrypted_journal_with_cleanup(p_journal_id)` → job id, then remove Storage paths from `pending_journal_asset_deletions`, then RPC `finish_journal_asset_deletion(p_job_id)` | |
| Delete account | Re-check the password (`signInWithPassword`), delete every journal as above, retry `pending_journal_asset_deletions`, remove any leftover Storage objects under `{userId}/`, then RPC `delete_own_account()` (migration 010; refuses with `account_cleanup_pending` / `account_media_remaining`). Then forget the master key and local drafts and sign out. Web page: `/account/delete` (public explanation, sign-in needed to delete); in-app: web library link, mobile Settings → Delete account | |
| Load pages | RPC `load_encrypted_journal_snapshot(p_journal_id)` → `{revision, pages:[{id, encrypted_payload, position, updated_at}]}` | |
| Save pages | RPC `sync_encrypted_pages(p_journal_id, p_pages, p_expected_revision)` → new revision | whole journal replace, see §5 |
| Save changed pages (web only, optional) | RPC `sync_encrypted_pages_delta(p_journal_id, p_changed, p_order, p_expected_revision)` → new revision | `p_changed` = changed `{id, encrypted_payload}`; `p_order` = every page id in final order; same revision check and quotas as the full save (migration 011). Mobile may keep using the full RPC. |
| Photo upload | Storage bucket `encrypted-journal-assets`, path `{userId}/{journalId}/{assetId}.bin`, then `encrypted_assets` insert `id, journal_id, owner_id, storage_path, encrypted_metadata` | path must match exactly (migration 009 J-05) |
| Storage usage | RPC `encrypted_storage_usage()` → `{used_bytes, quota_bytes}` | |

## 3. Encryption [lib/crypto.ts]

All content is encrypted on the device. The server only sees ciphertext.

- Cipher: AES-256-GCM, 12-byte random IV, 128-bit tag appended to the
  ciphertext (WebCrypto layout: `ciphertext || tag`).
- Base64: standard alphabet with padding (`btoa`).
- `EncryptedValue` = `{ "ciphertext": b64, "iv": b64, "version": 1 }`.
  Plaintext is `UTF-8(JSON.stringify(value))`.
- `WrappedKey` = EncryptedValue + `{ "salt": b64(16 bytes), "kdf": "PBKDF2-SHA256", "iterations": 600000 }`.
  Wrapping key = PBKDF2-HMAC-SHA256(UTF-8(secret), salt, iterations, 32 bytes).
  The plaintext is the raw 32-byte key being wrapped. Always read
  `iterations` from the stored value; write 600000.
- Recovery code = 26 Crockford base32 characters (`0-9A-Z` without
  I, L, O, U; each from one random byte `& 31`, 130 bits), upper case.
  Shown in groups of four separated by spaces. `normalizeRecoveryCode`
  removes whitespace; for a current code it also removes dashes, upper-cases
  and reads I/L as 1 and O as 0. Codes made before December 2026 are
  43-character base64url (32 random bytes, no padding) and are used exactly
  as typed apart from whitespace. The normalized code is the PBKDF2 secret.
- Account master key: random AES-256 key. Stored twice in `user_key_bundles`:
  wrapped by the account password and by the recovery code. Created on the
  first successful sign-in when no bundle exists. That first recovery code is
  not shown (no save step before the person has written anything) and never
  stored; the client marks the code unconfirmed (§3.1) and the library asks
  for a new code once the account has at least one journal.
- Journal key: random AES-256 key per journal. `wrapped_key_by_master` is a
  `MasterWrappedKey`, which has three accepted shapes:
  1. Legacy: a WrappedKey whose secret is `base64(raw master key)` (PBKDF2).
  2. Current: the legacy WrappedKey plus `fast_wrap`:
     `{ ciphertext, iv, version: 1, kdf: "AES-GCM-MASTER" }` = raw journal key
     encrypted directly with the master key.
  3. Short-lived: the fast wrap alone at the top level.
  Readers try the fast wrap first, then the legacy wrap. Writers write shape 2
  so that older clients can still open the journal.
- Journal metadata (`encrypted_metadata`) = EncryptedValue of
  `{ title, tone, label, cover? }` under the journal key.
- Page payload (`encrypted_payload`) = EncryptedValue of the page (§4) under
  the journal key.
- Photo bytes: AES-GCM under the journal key, uploaded as raw
  `ciphertext || tag` (no JSON, no base64). The IV and type live in the
  asset row's `encrypted_metadata` = EncryptedValue of
  `{ iv, mimeType, name, version: 1 }`.
- Unlocked keys may be kept on the device (web: IndexedDB, non-extractable
  except where the format needs raw bytes; mobile: platform secure storage)
  unless the user turns on high-security mode.

### 3.1 Recovery code: saving it, replacing it, losing it

- **Save step.** Whenever a recovery code is created, the client shows it on
  a save screen (web: download `scraply-recovery-code.txt`, copy, print;
  mobile: save/share the same file, copy). One save action enables "I saved
  it"; nothing has to be typed or ticked. Where the screen allows it the
  person may choose "Remind me later" instead. Until the code is confirmed the client
  keeps `pin-paper-recovery-unconfirmed:{userId}` (web localStorage, mobile
  shared preferences) and the library shows a gentle reminder that creates a
  new code (with the password), since the skipped code is never shown again.
- **New code (Settings).** Re-check the password with Supabase Auth, unwrap
  the master key from `wrapped_by_password` with it, write only a new
  `wrapped_by_recovery`. The old code stops working; journals are untouched.
  Web: the library's "Recovery code" dialog (the library link or the reminder opens it; `/account/recovery-code` redirects to the library with `?recovery-code`); mobile: Settings → Recovery code.
- **Reset link with the key still on this device (web).** On
  `/account/recovery`, if the browser still holds the master key
  (IndexedDB, not high-security mode) and it opens at least one of the
  account's journals (or there are none), the person can set a new password
  without the code. Both wraps are replaced together (new password wrap and a
  new recovery code), so the bundle never mixes keys.
- **No code at all ("I don't have my recovery code").** The old content can
  never be decrypted. After an explicit warning, a checkbox and typing
  `DELETE` (Turkish: `SİL`): set the new password (a `same_password` error on
  retry is ignored), delete every journal and photo as in account deletion
  (§2), forget local keys and drafts, then upsert a brand-new bundle (new
  master key, new recovery code) and show the save step. If content deletion
  fails, the old bundle stays and the person retries. The account and email
  stay the same. Mobile signed-out users need the current password for this
  path; with a forgotten password, mobile sends the reset email whose link
  opens the web recovery page.

`mobile/test/crypto_compat_test.dart` decrypts values made by `lib/crypto.ts`
and `mobile/tool/verify_dart_fixtures.mjs` decrypts values made by Dart, so a
format drift on either side fails a test.

## 4. Page data model [lib/journal-model.ts, lib/page-repository.ts]

A page payload is a JSON object. Fields and defaults (what a reader assumes
when a field is missing) are:

| Field | Type | Default |
|---|---|---|
| pageName | string | `Page N` |
| pageDate | `YYYY-MM-DD` | today |
| title | string | `Today, I want to remember…` |
| note | string | `""` |
| placed | Sticker[] `{id, value, x, y, rotation, size?, z?, opacity?, kind?: "sticker"\|"tape", category?, locked?}` | `[]` |
| photos | `{id, assetId, x, y, rotation, framed, z, size, shape: "square"\|"round"\|"soft"\|"wavy", frameStyle?: "polaroid"\|"thin"\|"tape"\|"film", locked?, fullPage?, focusX?, focusY?, zoom?, caption?, captionColor?}` | `[]` |
| drawingData | `data:image/(png\|webp);base64,…` ≤ 512 KB, inline | absent |
| drawingAssetId | legacy asset reference | absent |
| joys, joysVisible, joyLocked, joyPosition, joyTitle, joyColor, joyTextColor | little-joys card | `[]`, true, false, `{x:53,y:61}`, `little joys`, `#eee2a9`, `#66564b` |
| templateLocked | boolean; true stops moving or resizing the template card (web drag, mobile sliders). Ticking cells still works | `false` |
| template | `free` `habit` `mood` `weekly` `todo` (more may be added) | `free` |
| templateTitle, templateBackground, templateBorderColor, templateLayout | | `""`, true, `#cdbfb1`, `{x:12,y:31,width:79,height:57}` |
| trackerChecks, todoItems `{id,text,done}`, moodEntries `{marker,color}`, weeklyNotes | template data | `[]` |
| freeTexts `{id,text,x,y,rotation,size,z,locked?}` | | `[]` |
| pattern, paperColor, font, fontSize, textColor | paper | `lined`, `#fffdf7`, `hand`, 18, `#66564b` |
| hideBorders | optional boolean; true hides the rule under the date header on web. Mobile has no such rule and only keeps the field. Lined paper has no margin line on either client. Absent = false | absent |

- Templates: habit (`trackerChecks`, 35 booleans), mood (`moodEntries`, 31
  `{marker,color}`, never-set days are `null`), weekly (`weeklyNotes`, 7 strings
  ≤120), vision (`visionGoals` ≤40 `{id,category,text≤80,done,x?,y?,width?,color?}`; x/y/width are page %, width 20–90 default 42, color `#rrggbb`; a note without x/y sits in an automatic spot; the vision page has no card: notes sit anywhere on the page and are dragged and pinched) are edited on
  both clients. Changing a page to `vision` sets the strip layout, hides the
  joys card and switches that page to cork paper; leaving it restores the
  default layout (`applyTemplate` = web `changeTemplate`).
  `tests/mobile-template-fixture.test.ts` checks the pages mobile writes.
- Drawing: `drawingData` is one transparent image of the whole page box. The
  web writes WebP, mobile writes PNG; both read both. Mobile draws strokes at
  840 px wide (page aspect 7:10), with the web's pen widths (fine 2, pencil 3,
  brush 7, highlighter 8…13, eraser 22 at 560 px), opacity (pencil .62,
  highlighter .12 multiply) and a highlighter that keeps its start line.
  `mobile/test/drawing_test.dart` has the web validator check the Dart output.
- Full-page picture: a photo with `fullPage: true` covers the whole page (at most
  one per page). It keeps `x`, `y` and `size` for clients that do not know the
  field and for turning it back into a photo. It fills the page box like CSS
  `object-fit: cover`, enlarged by `zoom` (1–3, default 1); `focusX`/`focusY`
  (0–100, default 50) say which part stays in view: the hidden width and height
  are split `focus : 100 - focus` between left/top and right/bottom. It lies
  under everything else. Page name, note, little joys, template and quote are
  kept but not shown. `caption` is `none` (default), `title` (page date and
  title on the picture in `captionColor`) or `label` (the same on a paper label).
  Drawings, loose photos, stickers and free texts stay on top.
- `x`, `y` (and `templateLayout`) are percentages of the page box, so a page
  looks the same on any screen size.
- Never send `src`, `loadError` or blob/object URLs: they are device-local.
- **Unknown fields must round-trip.** A client that does not understand a
  field (for example a new template added on web first) keeps it unchanged
  when it saves the page. Mobile edits a copy of the decrypted JSON map and
  never rebuilds a page from its own model.
- Page ids are UUID v4. Positions are 0…n-1 with no gaps.
- Standalone vision board (mobile): a normal journal row whose encrypted
  metadata also has `kind: "board"` and that holds one `vision` page. Mobile
  hides it from the shelf and opens it from the "Vision board" button; there
  is one per account. No migration. Web has no such field yet and lists it as
  an ordinary journal called "Vision board" (web should hide `kind: board`
  from the library when it adds a board entry point). Unknown metadata keys
  round-trip on rename.
- Journal `Book` = `{ title, tone, label, cover? }`; `cover` is one of
  `journal-1`…`journal-13` (images in `public/covers`, scaled copies in
  `mobile/assets/covers`).

## 5. Sync and conflicts [lib/page-repository.ts, migration 004/009]

- Every journal has `content_revision`. Load returns it. Save sends the
  whole page list plus `p_expected_revision`; the server replaces all pages
  in one transaction and returns `revision + 1`. Pages left out are deleted.
- If someone else saved first, the RPC raises `journal_revision_conflict`.
  The client must not retry blindly or overwrite. It keeps the local draft
  and offers: "keep both" (save the draft as a new journal, re-encrypting
  photos under the new journal key) or "discard my draft and reload".
- Autosave: about one second after the last edit, saves go through one
  queue per client so two saves never race.
- Offline: edits are kept in an encrypted local draft (encrypted with the
  account master key) with the base revision, and synced when online.
- New photos upload (at most 3 at once, retried 3 times with backoff) before
  the page RPC, so the page never references a missing asset.
- Assets are immutable. Clients never delete individual assets; Storage is
  freed only when a journal is deleted (§2).

## 6. Limits [migrations 003, 005, 009, lib/image-compression.ts]

- Photos: source image ≤ 10 MB, resized to ≤ 1600 px on the long side,
  WebP (or JPEG where WebP encoding is unavailable) at ~0.78 quality,
  ≤ 2 MB after compression. Server rejects any object > 2 MB + 16 bytes.
- Drawing: inline data URL ≤ 512 KB.
- Each encrypted page payload ≤ 2 MB; one save ≤ 500 pages and ≤ 8 MB.
- Account: 250 MB total (encrypted page bytes + Storage objects). Server
  errors `encrypted_storage_quota_exceeded`, `page_payload_too_large`,
  `page_batch_too_large`, `encrypted_asset_too_large` map to the same user
  messages on both clients.

## 7. Design tokens [app/styles/tokens.css, app/themes.css]

`mobile/lib/core/theme/tokens.dart` mirrors the web tokens: 8 px spacing
grid, type scale 12/14/16/20/24 with 4 px-multiple line heights, radii
8/8/12/16/pill, 44 px minimum touch target, motion 150/220 ms, and the light
(Rose & Ink cream and rose) and dark (warm cocoa and blush) colour roles. Paper, covers and user-picked
ink keep their own colours on both clients.

## 8. Language

English and Turkish on both clients. Turkish strings follow `lib/i18n.ts`.

- Mobile sign-up confirmation links use `com.scraply.app://auth-callback` (opens the app, then asks for the password); web sign-up is unchanged.
