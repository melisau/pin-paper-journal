/// Account key bundle: unlock, first-time creation, recovery and the
/// on-device copy of the master key (web: components/auth-form.tsx,
/// components/recovery-form.tsx, lib/key-vault.ts).
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../crypto/journal_crypto.dart';
import 'errors.dart';

class UnlockResult {
  UnlockResult(this.masterKey, {this.newRecoveryCode});
  final JournalKey masterKey;

  /// Set only when the key bundle was just created: show it once.
  final String? newRecoveryCode;
}

class PasswordNoLongerOpensKey implements Exception {
  @override
  String toString() =>
      'Your account password is valid, but it no longer opens the journal encryption key. Use your recovery code to reconnect it.';
}

class KeyService {
  KeyService(this._client, {FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();

  final SupabaseClient _client;
  final FlutterSecureStorage _storage;

  static String _masterKeyName(String userId) => 'pin-paper-master-key:$userId';
  static const _highSecurityName = 'pin-paper-high-security';

  Future<bool> isHighSecurity() async => (await _storage.read(key: _highSecurityName)) == 'true';

  Future<void> setHighSecurity(bool enabled, String? userId) async {
    await _storage.write(key: _highSecurityName, value: '$enabled');
    if (enabled && userId != null) await _storage.delete(key: _masterKeyName(userId));
  }

  /// Opens the master key kept on this device after an earlier sign-in.
  Future<JournalKey?> restore(String userId) async {
    if (await isHighSecurity()) return null;
    final stored = await _storage.read(key: _masterKeyName(userId));
    if (stored == null) return null;
    try {
      return JournalKey.fromBase64(stored);
    } on JournalCryptoException {
      await _storage.delete(key: _masterKeyName(userId));
      return null;
    }
  }

  Future<void> remember(String userId, JournalKey key) async {
    if (await isHighSecurity()) return;
    await _storage.write(key: _masterKeyName(userId), value: key.toBase64());
  }

  Future<void> forget(String userId) => _storage.delete(key: _masterKeyName(userId));

  /// Opens the account key with the password, or creates the bundle on the
  /// very first sign-in of the account (on either client).
  Future<UnlockResult> unlockWithPassword(String userId, String password) async {
    final row = await _client
        .from('user_key_bundles')
        .select('user_id, wrapped_by_password')
        .eq('user_id', userId)
        .maybeSingle();
    if (row != null) {
      try {
        final key = await unwrapKey(Map<String, dynamic>.from(row['wrapped_by_password'] as Map), password);
        await remember(userId, key);
        return UnlockResult(key);
      } on JournalCryptoException {
        throw PasswordNoLongerOpensKey();
      }
    }
    final bundle = await createAccountKeyBundle(password);
    try {
      await _client.from('user_key_bundles').insert({
        'user_id': userId,
        'wrapped_by_password': bundle.wrappedByPassword,
        'wrapped_by_recovery': bundle.wrappedByRecovery,
      });
    } on PostgrestException catch (error) {
      throwServerError(error.message);
    }
    await remember(userId, bundle.masterKey);
    return UnlockResult(bundle.masterKey, newRecoveryCode: bundle.recoveryCode);
  }

  /// Recovery: the recovery code opens the key, then the account password and
  /// the password wrap are both changed (web: recovery-form.tsx).
  Future<JournalKey> recover(String userId, String recoveryCode, String newPassword) async {
    final row = await _client.from('user_key_bundles').select('wrapped_by_recovery').eq('user_id', userId).single();
    final ({JournalKey masterKey, Map<String, dynamic> wrappedByPassword}) recovered;
    try {
      recovered = await rewrapAccountKeyWithRecovery(
          Map<String, dynamic>.from(row['wrapped_by_recovery'] as Map), recoveryCode, newPassword);
    } on JournalCryptoException {
      throw JournalException('That recovery code does not match this account.');
    }
    await _client.auth.updateUser(UserAttributes(password: newPassword));
    try {
      await _client
          .from('user_key_bundles')
          .update({'wrapped_by_password': recovered.wrappedByPassword, 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('user_id', userId);
    } on PostgrestException catch (error) {
      throw JournalException(
          'Your password changed, but the encryption key could not be updated: ${error.message}. Retry with the same new password and recovery code.');
    }
    await remember(userId, recovered.masterKey);
    return recovered.masterKey;
  }

  /// Settings: a new recovery code. The password opens the master key from the
  /// server bundle, so the code always matches the key the journals use. The
  /// caller checks the password with Supabase Auth first (web: rotateRecoveryCode).
  Future<String> rotateRecoveryCode(String userId, String password) async {
    final row = await _client.from('user_key_bundles').select('wrapped_by_password').eq('user_id', userId).single();
    final JournalKey master;
    try {
      master = await unwrapKey(Map<String, dynamic>.from(row['wrapped_by_password'] as Map), password);
    } on JournalCryptoException {
      throw PasswordNoLongerOpensKey();
    }
    final rotated = await createRecoveryWrap(master);
    try {
      await _client
          .from('user_key_bundles')
          .update({
            'wrapped_by_recovery': rotated.wrappedByRecovery,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('user_id', userId);
    } on PostgrestException catch (error) {
      throwServerError(error.message);
    }
    return rotated.recoveryCode;
  }

  /// Lost recovery code: a brand-new master key and recovery code replace the
  /// bundle. The caller has already deleted the content the old key protected
  /// (web: startFreshVault).
  Future<UnlockResult> startFreshVault(String userId, String newPassword) async {
    final bundle = await createAccountKeyBundle(newPassword);
    try {
      await _client.from('user_key_bundles').upsert({
        'user_id': userId,
        'wrapped_by_password': bundle.wrappedByPassword,
        'wrapped_by_recovery': bundle.wrappedByRecovery,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');
    } on PostgrestException catch (error) {
      throwServerError(error.message);
    }
    await forget(userId);
    await remember(userId, bundle.masterKey);
    return UnlockResult(bundle.masterKey, newRecoveryCode: bundle.recoveryCode);
  }
}
