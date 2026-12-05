/// Permanent account deletion (web: lib/account-repository.ts).
library;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'errors.dart';
import 'journal_repository.dart';

class WrongPasswordException implements Exception {
  @override
  String toString() => 'That password is not correct.';
}

class AccountCleanupException implements Exception {
  @override
  String toString() => 'Some photos could not be removed yet. Nothing else was lost; please try again in a moment.';
}

class AccountRepository {
  AccountRepository(this._client, this._journals);

  final SupabaseClient _client;
  final JournalRepository _journals;

  /// Re-checks the password, deletes every journal and photo, then the auth
  /// user (RPC `delete_own_account`). Does not touch local keys or caches.
  Future<void> deleteOwnAccount(String password, {required String? userId, required String? email}) async {
    if (userId == null || email == null) throw JournalException('Sign in');
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
    } on AuthException {
      throw WrongPasswordException();
    }
    await deleteAllEncryptedContent(userId);
    try {
      await _client.rpc('delete_own_account');
    } on PostgrestException catch (e) {
      if (RegExp('account_cleanup_pending|account_media_remaining').hasMatch(e.message)) {
        throw AccountCleanupException();
      }
      throwServerError(e.message);
    }
  }

  /// Deletes every journal, page and encrypted photo, and any Storage object
  /// left under `{userId}/`. Used by account deletion and by the "lost
  /// recovery code" vault reset (web: deleteAllEncryptedContent).
  Future<void> deleteAllEncryptedContent(String userId) async {
    try {
      final rows = await _client.from('journals').select('id');
      for (final row in rows) {
        await _journals.delete(row['id'] as String);
      }
      final jobs = await _client.from('pending_journal_asset_deletions').select('id, storage_paths');
      for (final job in jobs) {
        await _client.storage.from(assetBucket).remove(List<String>.from(job['storage_paths'] as List));
        await _client.rpc('finish_journal_asset_deletion', params: {'p_job_id': job['id']});
      }
      final storage = _client.storage.from(assetBucket);
      final leftovers = <String>[];
      for (final folder in await storage.list(path: userId)) {
        final files = await storage.list(path: '$userId/${folder.name}');
        if (files.isEmpty) leftovers.add('$userId/${folder.name}');
        for (final file in files) {
          leftovers.add('$userId/${folder.name}/${file.name}');
        }
      }
      if (leftovers.isNotEmpty) await storage.remove(leftovers);
    } on PostgrestException catch (e) {
      throwServerError(e.message);
    } on StorageException {
      throw AccountCleanupException();
    }
  }
}
