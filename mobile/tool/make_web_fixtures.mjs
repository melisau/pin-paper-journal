// Writes test/fixtures/web_fixtures.json using the web app's own lib/crypto.ts.
// Run from mobile/: node --experimental-strip-types tool/make_web_fixtures.mjs
import { writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import * as web from "../../lib/crypto.ts";

const out = fileURLToPath(new URL("../test/fixtures/web_fixtures.json", import.meta.url));
const password = "correct horse ğüşiöç 🔐";
const account = await web.createAccountKeyBundle(password);
const journal = await web.createJournalKeyBundle(account.masterKey);
const fastOnly = await web.rewrapJournalKeyForMaster(account.masterKey, journal.journalKey);
const metadata = { title: "Ağustos günlüğü", tone: "rose", label: "yaz notları ☀️", cover: "journal-3" };
const page = {
  pageName: "Page 1", pageDate: "2026-12-05", title: "Bugün hatırlamak istediğim…", note: "İlk satır\nikinci satır 🌼",
  placed: [{ id: 1, value: "🌼", x: 84, y: 12, rotation: 8 }], photos: [{ id: 7, assetId: "00000000-0000-4000-8000-000000000000", x: 10, y: 20, rotation: 2, framed: true, z: 3, size: 180, shape: "soft" }],
  joys: [{ id: 1, text: "kahve", done: true }], joysVisible: true, template: "todo", todoItems: [{ id: 1, text: "su iç", done: false }],
  pattern: "lined", paperColor: "#fffdf7", font: "hand", fontSize: 18, textColor: "#66564b", futureWebOnlyField: { kept: true },
};
const binary = new Uint8Array(4096).map((_, index) => (index * 31 + 7) % 256);
const encryptedBinary = await web.encryptBinary(binary.buffer, journal.journalKey);
const raw = async key => Buffer.from(await crypto.subtle.exportKey("raw", key)).toString("base64");

writeFileSync(out, JSON.stringify({
  generatedBy: "lib/crypto.ts",
  password,
  recoveryCode: account.recoveryCode,
  masterKeyRaw: await raw(account.masterKey),
  journalKeyRaw: await raw(journal.journalKey),
  wrappedByPassword: account.wrappedByPassword,
  wrappedByRecovery: account.wrappedByRecovery,
  wrappedKeyByMaster: journal.wrappedByMaster,
  wrappedKeyFastOnly: fastOnly,
  metadata, encryptedMetadata: await web.encryptJson(metadata, journal.journalKey),
  page, encryptedPage: await web.encryptJson(page, journal.journalKey),
  binaryBase64: Buffer.from(binary).toString("base64"),
  encryptedBinary: { ciphertextBase64: Buffer.from(encryptedBinary.ciphertext).toString("base64"), iv: encryptedBinary.iv },
}, null, 2) + "\n");
console.log(`wrote ${out}`);
