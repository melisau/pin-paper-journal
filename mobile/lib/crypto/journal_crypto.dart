/// Byte-for-byte port of the web app's `lib/crypto.ts`.
///
/// Every format here is shared with the web client (see SHARED_CONTRACT.md
/// §3). Do not change a field name, encoding or algorithm without changing
/// `lib/crypto.ts` and the compatibility fixtures in the same pull request.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const int pbkdf2Iterations = 600000;
const int _ivLength = 12;
const int _saltLength = 16;
const int _tagLength = 16;

final AesGcm _aes = AesGcm.with256bits(nonceLength: _ivLength);
final Random _random = Random.secure();

class JournalCryptoException implements Exception {
  JournalCryptoException(this.message);
  final String message;
  @override
  String toString() => message;
}

Uint8List randomBytes(int length) => Uint8List.fromList(List<int>.generate(length, (_) => _random.nextInt(256)));

String bytesToBase64(List<int> bytes) => base64.encode(bytes);

Uint8List base64ToBytes(Object? value) {
  if (value is! String || value.isEmpty) {
    throw JournalCryptoException('Encrypted data is incomplete or invalid.');
  }
  try {
    return base64.decode(value);
  } on FormatException {
    throw JournalCryptoException('Encrypted data is incomplete or invalid.');
  }
}

/// A 256-bit AES-GCM key. Raw bytes are kept because the shared format
/// needs them (journal keys are wrapped as raw bytes, legacy wraps use the
/// base64 of the raw master key as a PBKDF2 secret).
class JournalKey {
  JournalKey(List<int> bytes) : bytes = Uint8List.fromList(bytes) {
    if (this.bytes.length != 32) {
      throw JournalCryptoException('Encrypted data is incomplete or invalid.');
    }
  }
  final Uint8List bytes;
  SecretKey get secretKey => SecretKey(bytes);
  String toBase64() => bytesToBase64(bytes);
  static JournalKey fromBase64(String value) => JournalKey(base64ToBytes(value));
}

JournalKey generateEncryptionKey() => JournalKey(randomBytes(32));

/// Crockford base32: no I, L, O or U, so a written-down code cannot be misread.
const _recoveryAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const _recoveryLength = 26;

/// Codes made before December 2026: 32 random bytes, base64url without padding.
const _legacyRecoveryLength = 43;

/// 26 Crockford base32 characters (130 random bits), upper case (same as the web).
String createRecoveryCode() => [for (final byte in randomBytes(_recoveryLength)) _recoveryAlphabet[byte & 31]].join();

/// WebCrypto output layout: ciphertext followed by the 16-byte tag.
Future<Uint8List> _encrypt(List<int> plaintext, SecretKey key, List<int> iv) async {
  final box = await _aes.encrypt(plaintext, secretKey: key, nonce: iv);
  return Uint8List.fromList([...box.cipherText, ...box.mac.bytes]);
}

Future<Uint8List> _decrypt(List<int> data, SecretKey key, List<int> iv) async {
  if (data.length < _tagLength) {
    throw JournalCryptoException('Encrypted data is incomplete or invalid.');
  }
  final split = data.length - _tagLength;
  try {
    final clear = await _aes.decrypt(
      SecretBox(data.sublist(0, split), nonce: iv, mac: Mac(data.sublist(split))),
      secretKey: key,
    );
    return Uint8List.fromList(clear);
  } on SecretBoxAuthenticationError {
    throw JournalCryptoException('The data could not be decrypted with this key.');
  }
}

Future<SecretKey> _derivePasswordKey(String secret, List<int> salt, int iterations) {
  final pbkdf2 = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256);
  return pbkdf2.deriveKeyFromPassword(password: secret, nonce: salt);
}

/// `{ciphertext, iv, version: 1}` with `JSON.stringify(value)` as plaintext.
Future<Map<String, dynamic>> encryptJson(Object? value, JournalKey key) async {
  final iv = randomBytes(_ivLength);
  final ciphertext = await _encrypt(utf8.encode(jsonEncode(value)), key.secretKey, iv);
  return {'ciphertext': bytesToBase64(ciphertext), 'iv': bytesToBase64(iv), 'version': 1};
}

Future<dynamic> decryptJson(Map<String, dynamic> value, JournalKey key) async {
  final clear = await _decrypt(base64ToBytes(value['ciphertext']), key.secretKey, base64ToBytes(value['iv']));
  return jsonDecode(utf8.decode(clear));
}

class EncryptedBinary {
  EncryptedBinary(this.ciphertext, this.iv);
  final Uint8List ciphertext;
  final String iv;
}

Future<EncryptedBinary> encryptBinary(List<int> value, JournalKey key) async {
  final iv = randomBytes(_ivLength);
  return EncryptedBinary(await _encrypt(value, key.secretKey, iv), bytesToBase64(iv));
}

Future<Uint8List> decryptBinary(List<int> value, String iv, JournalKey key) =>
    _decrypt(value, key.secretKey, base64ToBytes(iv));

/// PBKDF2-SHA256 wrap. Always written with 600 000 iterations.
Future<Map<String, dynamic>> wrapKey(JournalKey key, String secret, {int iterations = pbkdf2Iterations}) async {
  final salt = randomBytes(_saltLength);
  final iv = randomBytes(_ivLength);
  final wrapping = await _derivePasswordKey(secret, salt, iterations);
  final ciphertext = await _encrypt(key.bytes, wrapping, iv);
  return {
    'ciphertext': bytesToBase64(ciphertext),
    'iv': bytesToBase64(iv),
    'salt': bytesToBase64(salt),
    'kdf': 'PBKDF2-SHA256',
    'iterations': iterations,
    'version': 1,
  };
}

Future<JournalKey> unwrapKey(Map<String, dynamic> value, String secret) async {
  final iterations = value['iterations'];
  if (iterations is! int || iterations <= 0) {
    throw JournalCryptoException('Encrypted data is incomplete or invalid.');
  }
  final wrapping = await _derivePasswordKey(secret, base64ToBytes(value['salt']), iterations);
  return JournalKey(await _decrypt(base64ToBytes(value['ciphertext']), wrapping, base64ToBytes(value['iv'])));
}

class AccountKeyBundle {
  AccountKeyBundle(this.masterKey, this.recoveryCode, this.wrappedByPassword, this.wrappedByRecovery);
  final JournalKey masterKey;
  final String recoveryCode;
  final Map<String, dynamic> wrappedByPassword;
  final Map<String, dynamic> wrappedByRecovery;
}

Future<AccountKeyBundle> createAccountKeyBundle(String password) async {
  final master = generateEncryptionKey();
  final recovery = createRecoveryCode();
  return AccountKeyBundle(master, recovery, await wrapKey(master, password), await wrapKey(master, recovery));
}

/// Raw journal key encrypted directly with the master key.
Future<Map<String, dynamic>> rewrapJournalKeyForMaster(JournalKey master, JournalKey journalKey) async {
  final iv = randomBytes(_ivLength);
  final ciphertext = await _encrypt(journalKey.bytes, master.secretKey, iv);
  return {'ciphertext': bytesToBase64(ciphertext), 'iv': bytesToBase64(iv), 'version': 1, 'kdf': 'AES-GCM-MASTER'};
}

/// Shape 2 of MasterWrappedKey: legacy PBKDF2 wrap plus `fast_wrap`.
Future<Map<String, dynamic>> addLegacyJournalWrap(
  JournalKey master,
  JournalKey journalKey,
  Map<String, dynamic> fastWrap,
) async {
  return {...await wrapKey(journalKey, master.toBase64()), 'fast_wrap': fastWrap};
}

class JournalKeyBundle {
  JournalKeyBundle(this.journalKey, this.wrappedByMaster);
  final JournalKey journalKey;
  final Map<String, dynamic> wrappedByMaster;
}

Future<JournalKeyBundle> createJournalKeyBundle(JournalKey master) async {
  final journalKey = generateEncryptionKey();
  final fast = await rewrapJournalKeyForMaster(master, journalKey);
  return JournalKeyBundle(journalKey, await addLegacyJournalWrap(master, journalKey, fast));
}

/// Reads all three accepted MasterWrappedKey shapes, fast wrap first.
Future<JournalKey> unwrapJournalKey(JournalKey master, Map<String, dynamic> wrapped) async {
  final Object? nested = wrapped['fast_wrap'];
  final Map<String, dynamic>? fast = wrapped['kdf'] == 'AES-GCM-MASTER'
      ? wrapped
      : nested is Map
      ? Map<String, dynamic>.from(nested)
      : null;
  if (fast != null && fast['kdf'] == 'AES-GCM-MASTER') {
    final raw = await _decrypt(base64ToBytes(fast['ciphertext']), master.secretKey, base64ToBytes(fast['iv']));
    return JournalKey(raw);
  }
  if (wrapped['kdf'] != 'PBKDF2-SHA256') {
    throw JournalCryptoException('Encrypted data is incomplete or invalid.');
  }
  return unwrapKey(wrapped, master.toBase64());
}

/// Recovery flow: open the master key with the recovery code and wrap it
/// again with a new password.
Future<({JournalKey masterKey, Map<String, dynamic> wrappedByPassword})> rewrapAccountKeyWithRecovery(
  Map<String, dynamic> wrappedByRecovery,
  String recoveryCode,
  String newPassword,
) async {
  final master = await unwrapKey(wrappedByRecovery, normalizeRecoveryCode(recoveryCode));
  return (masterKey: master, wrappedByPassword: await wrapKey(master, newPassword));
}

/// Removes the spaces and line breaks people add when they copy or write the
/// code down. A current (base32) code also forgives dashes, lower case and
/// I/L/O typed for 1/1/0; a legacy 43-character code is kept as typed
/// (web: normalizeRecoveryCode).
String normalizeRecoveryCode(String code) {
  final compact = code.replaceAll(RegExp(r'\s+'), '');
  if (compact.length == _legacyRecoveryLength) return compact;
  final base32 = compact.replaceAll('-', '').toUpperCase().replaceAll(RegExp('[IL]'), '1').replaceAll('O', '0');
  return base32.length == _recoveryLength && base32.split('').every(_recoveryAlphabet.contains) ? base32 : compact;
}

/// Groups of four for reading and writing down (web: formatRecoveryCode).
String formatRecoveryCode(String code) {
  final raw = normalizeRecoveryCode(code);
  return [for (var i = 0; i < raw.length; i += 4) raw.substring(i, i + 4 > raw.length ? raw.length : i + 4)].join(' ');
}

/// A fresh recovery code and its wrap of the existing master key
/// (web: createRecoveryWrap).
Future<({String recoveryCode, Map<String, dynamic> wrappedByRecovery})> createRecoveryWrap(JournalKey master) async {
  final code = createRecoveryCode();
  return (recoveryCode: code, wrappedByRecovery: await wrapKey(master, code));
}
