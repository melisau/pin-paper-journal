// Decrypts test/fixtures/dart_fixtures.json (written by crypto_compat_test.dart)
// with the web app's lib/crypto.ts. Exits non-zero on any mismatch.
// Run from mobile/: node --experimental-strip-types tool/verify_dart_fixtures.mjs
import { readFileSync } from "node:fs";
import { isDeepStrictEqual } from "node:util";
import * as web from "../../lib/crypto.ts";

const path = new URL("../test/fixtures/dart_fixtures.json", import.meta.url);
const f = JSON.parse(readFileSync(path, "utf8"));
const raw = async key => Buffer.from(await crypto.subtle.exportKey("raw", key)).toString("base64");
const check = (ok, what) => { if (!ok) { console.error(`MISMATCH: ${what}`); process.exit(1); } };

const master = await web.unwrapKey(f.wrappedByPassword, f.password);
check(await raw(master) === f.masterKeyRaw, "master key from password");
check(await raw(await web.unwrapKey(f.wrappedByRecovery, f.recoveryCode)) === f.masterKeyRaw, "master key from recovery code");
const journalKey = await web.unwrapJournalKey(master, f.wrappedKeyByMaster);
check(await raw(journalKey) === f.journalKeyRaw, "journal key (fast wrap)");
const legacy = { ...f.wrappedKeyByMaster };
delete legacy.fast_wrap;
check(await raw(await web.unwrapJournalKey(master, legacy)) === f.journalKeyRaw, "journal key (legacy PBKDF2 wrap)");
check(isDeepStrictEqual(await web.decryptJson(f.encryptedMetadata, journalKey), f.metadata), "metadata");
check(isDeepStrictEqual(await web.decryptJson(f.encryptedPage, journalKey), f.page), "page payload");
const clear = await web.decryptBinary(Buffer.from(f.encryptedBinary.ciphertextBase64, "base64"), f.encryptedBinary.iv, journalKey);
check(Buffer.from(clear).toString("base64") === f.binaryBase64, "binary asset");
console.log("web decrypted every Dart fixture");
