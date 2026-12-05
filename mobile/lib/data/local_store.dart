/// Device-local, encrypted storage: offline drafts and photos that have not
/// been uploaded yet. Everything is encrypted with the account master key,
/// like the web's encrypted cloud drafts (lib/cloud-drafts.ts).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../crypto/journal_crypto.dart';
import 'journal_page.dart';

class LocalDraft {
  LocalDraft({required this.pages, required this.baseRevision, required this.pendingSync, required this.updatedAt});
  final List<JournalPage> pages;
  final int? baseRevision;
  final bool pendingSync;
  final DateTime updatedAt;
}

class LocalStore {
  LocalStore([this._root]);

  Directory? _root;

  Future<Directory> _dir(String name) async {
    final root = _root ??= await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/$name');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<File> _draftFile(String userId, String journalId) async =>
      File('${(await _dir('drafts/$userId')).path}/$journalId.json');

  final Map<String, Future<void>> _writeQueues = {};

  /// Writes are queued per journal so the newest draft always lands last.
  Future<void> writeDraft(String userId, String journalId, JournalKey master, LocalDraft draft) {
    final name = '$userId/$journalId';
    final next = (_writeQueues[name] ?? Future.value())
        .catchError((_) {})
        .then((_) => _writeDraft(userId, journalId, master, draft));
    _writeQueues[name] = next;
    return next;
  }

  Future<void> _writeDraft(String userId, String journalId, JournalKey master, LocalDraft draft) async {
    final document = {
      'version': 2,
      'journalId': journalId,
      'baseRevision': draft.baseRevision,
      'pendingSync': draft.pendingSync,
      'updatedAt': draft.updatedAt.toUtc().toIso8601String(),
      'pages': [for (final page in draft.pages) {...page.data, 'id': page.id}],
    };
    final file = await _draftFile(userId, journalId);
    final tmp = File('${file.path}.${const Uuid().v4()}.tmp');
    await tmp.writeAsString(jsonEncode({'format': 'encrypted-mobile-draft', 'payload': await encryptJson(document, master)}),
        flush: true);
    await tmp.rename(file.path);
  }

  Future<LocalDraft?> readDraft(String userId, String journalId, JournalKey master) async {
    final file = await _draftFile(userId, journalId);
    if (!file.existsSync()) return null;
    try {
      final wrapper = jsonDecode(await file.readAsString()) as Map;
      final doc = await decryptJson(Map<String, dynamic>.from(wrapper['payload'] as Map), master) as Map;
      if (doc['journalId'] != journalId) return null;
      return LocalDraft(
        pages: [
          for (final raw in doc['pages'] as List)
            JournalPage(id: (raw as Map)['id'] as String, data: Map<String, dynamic>.from(raw)..remove('id')),
        ],
        baseRevision: doc['baseRevision'] as int?,
        pendingSync: doc['pendingSync'] == true,
        updatedAt: DateTime.tryParse(doc['updatedAt'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteDraft(String userId, String journalId) async {
    await (_writeQueues['$userId/$journalId'] ?? Future.value()).catchError((_) {});
    final file = await _draftFile(userId, journalId);
    if (file.existsSync()) await file.delete();
  }

  /// Keeps a compressed photo, encrypted, until it is uploaded.
  Future<String> savePendingPhoto(String userId, JournalKey master, Uint8List bytes) async {
    final token = const Uuid().v4();
    final encrypted = await encryptBinary(bytes, master);
    final dir = await _dir('pending/$userId');
    await File('${dir.path}/$token.bin').writeAsBytes(encrypted.ciphertext, flush: true);
    await File('${dir.path}/$token.iv').writeAsString(encrypted.iv, flush: true);
    return token;
  }

  Future<Uint8List?> readPendingPhoto(String userId, JournalKey master, String token) async {
    final dir = await _dir('pending/$userId');
    final data = File('${dir.path}/$token.bin');
    final iv = File('${dir.path}/$token.iv');
    if (!data.existsSync() || !iv.existsSync()) return null;
    return decryptBinary(await data.readAsBytes(), await iv.readAsString(), master);
  }

  Future<void> deletePendingPhoto(String userId, String token) async {
    final dir = await _dir('pending/$userId');
    for (final ext in ['bin', 'iv']) {
      final f = File('${dir.path}/$token.$ext');
      if (f.existsSync()) await f.delete();
    }
  }

  /// Removes every local draft and pending photo of [userId] (sign-out).
  Future<void> clearUser(String userId) async {
    for (final name in ['drafts/$userId', 'pending/$userId']) {
      final dir = await _dir(name);
      if (dir.existsSync()) await dir.delete(recursive: true);
    }
  }
}
