/// One open journal: pages, autosave, offline draft and conflicts.
/// Follows the web editor's rules (SHARED_CONTRACT.md §5).
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../crypto/journal_crypto.dart';
import '../data/errors.dart';
import '../data/image_processing.dart';
import '../data/journal_page.dart';
import '../data/local_store.dart';
import '../data/page_picture.dart';
import 'session_controller.dart';

enum SaveState { loading, saved, saving, offline, conflict, error }

const autosaveDelay = Duration(seconds: 1);

/// Errors that mean "no network", not "the server refused".
bool isOfflineError(Object error) =>
    error is SocketException ||
    error is TimeoutException ||
    error is HttpException ||
    error is AuthRetryableFetchException ||
    error.toString().contains('ClientException') ||
    error.toString().contains('Failed host lookup');

class JournalController extends ChangeNotifier {
  JournalController({required this.session, required this.book});

  final SessionController session;
  Book book;

  List<JournalPage> pages = const [];
  SaveState saveState = SaveState.loading;
  String? message;
  ({int done, int total})? assetProgress;

  int? _revision;
  JournalKey? _journalKey;
  Timer? _debounce;
  Future<void> _queue = Future.value();
  int _editGeneration = 0;
  int _savedGeneration = 0;
  bool _disposed = false;
  final Map<String, Uint8List> _pendingBytes = {};

  String get _userId => session.userId!;
  JournalKey get _master => session.masterKey;
  bool get hasUnsavedChanges => _editGeneration != _savedGeneration;

  Future<void> open() async {
    saveState = SaveState.loading;
    _notify();
    final draft = await session.local.readDraft(_userId, book.id, _master);
    try {
      _journalKey = await session.journals.journalKey(_master, book.id);
      final snapshot = await session.pages.load(book.id, _journalKey!);
      if (draft != null && draft.pendingSync) {
        pages = draft.pages;
        if (draft.baseRevision == snapshot.revision) {
          _revision = snapshot.revision;
          _editGeneration++;
          _scheduleSave(immediately: true);
        } else {
          // Someone saved after this draft was made: never overwrite.
          _revision = snapshot.revision;
          _setConflict();
          return;
        }
      } else {
        _revision = snapshot.revision;
        pages = snapshot.pages.isEmpty ? [JournalPage.first()] : snapshot.pages;
        saveState = SaveState.saved;
        message = null;
      }
    } catch (error) {
      if (draft != null) {
        pages = draft.pages;
        _revision = draft.baseRevision;
        if (draft.pendingSync) _editGeneration++;
      }
      _handleSaveError(error);
      if (pages.isEmpty && saveState == SaveState.offline) pages = [JournalPage.first()];
    }
    _notify();
  }

  // ----- editing -----

  void updatePage(int index, void Function(Map<String, dynamic> data) edit) {
    if (index < 0 || index >= pages.length) return;
    pages = [...pages]..[index] = pages[index].copyWith(edit);
    _changed();
  }

  int addPage({int? after}) {
    final at = (after ?? pages.length - 1) + 1;
    final style = pages.isEmpty ? null : pages[(after ?? pages.length - 1).clamp(0, pages.length - 1)];
    pages = [...pages]..insert(at, JournalPage.blank(pages.length + 1, styleFrom: style));
    _changed();
    return at;
  }

  /// Moves a page to a new position (like the web's move left/right).
  /// Page ids stay the same; positions are written from the list order.
  void movePage(int from, int to) {
    if (from == to || from < 0 || to < 0 || from >= pages.length || to >= pages.length) return;
    final next = [...pages];
    next.insert(to, next.removeAt(from));
    pages = next;
    _changed();
  }

  void deletePage(int index) {
    if (pages.length <= 1) return;
    pages = [...pages]..removeAt(index);
    _changed();
  }

  /// Compresses and keeps the photo encrypted on the phone; it is uploaded
  /// with the next save.
  Future<void> addPhoto(int pageIndex, String path) async {
    final file = File(path);
    final compressed = await compressPhoto(path, await file.length());
    final token = await session.local.savePendingPhoto(_userId, _master, compressed.bytes);
    _pendingBytes[token] = compressed.bytes;
    updatePage(pageIndex, (data) {
      final photos = (data['photos'] as List?) ?? <dynamic>[];
      final page = JournalPage(id: '', data: data);
      final count = photos.length;
      photos.add({
        'id': JournalPage.nextId(page.photos),
        'x': 18 + (count % 3) * 6,
        'y': 26 + (count % 3) * 6,
        'rotation': count.isEven ? -2 : 2,
        'framed': true,
        'z': JournalPage.nextZ(page),
        'size': 180,
        'shape': 'square',
        'pendingUpload': token,
        'pendingMime': compressed.mimeType,
      });
      data['photos'] = photos;
    });
  }

  /// Fills the page with a picture: one from the phone ([path]) or one that comes
  /// with the app ([bytes], WebP). It takes the same encrypted way as a photo.
  Future<void> setPagePicture(int pageIndex, {String? path, Uint8List? bytes, String? ink}) async {
    final picture = path == null
        ? (bytes: bytes!, mimeType: 'image/webp')
        : await compressPhoto(path, await File(path).length()).then((c) => (bytes: c.bytes, mimeType: c.mimeType));
    final color = ink ?? await captionInk(picture.bytes);
    final token = await session.local.savePendingPhoto(_userId, _master, picture.bytes);
    _pendingBytes[token] = picture.bytes;
    updatePage(pageIndex, (data) => replacePagePicture(data, {'pendingUpload': token, 'pendingMime': picture.mimeType}, ink: color));
  }

  /// Clear bytes of a photo, from the local pending copy or the encrypted asset.
  Future<Uint8List?> photoBytes(Map<String, dynamic> photo) async {
    final token = photo['pendingUpload'];
    if (token is String) {
      return _pendingBytes[token] ??= (await session.local.readPendingPhoto(_userId, _master, token))!;
    }
    final assetId = photo['assetId'];
    if (assetId is! String) return null;
    final key = _journalKey ??= await session.journals.journalKey(_master, book.id);
    return session.assets.load(assetId, key);
  }

  // ----- saving -----

  void _changed() {
    _editGeneration++;
    if (saveState != SaveState.conflict) {
      saveState = SaveState.saving;
      message = null;
    }
    _notify();
    unawaited(_writeDraft(pendingSync: true));
    if (saveState != SaveState.conflict) _scheduleSave();
  }

  void _scheduleSave({bool immediately = false}) {
    _debounce?.cancel();
    _debounce = Timer(immediately ? Duration.zero : autosaveDelay, () => saveNow());
  }

  Future<void> _writeDraft({required bool pendingSync}) => session.local.writeDraft(
        _userId,
        book.id,
        _master,
        LocalDraft(pages: pages, baseRevision: _revision, pendingSync: pendingSync, updatedAt: DateTime.now()),
      );

  /// Saves through one queue so two saves never race (like the web).
  Future<void> saveNow() {
    _debounce?.cancel();
    _queue = _queue.catchError((_) {}).then((_) => _saveOnce());
    return _queue;
  }

  Future<void> _saveOnce() async {
    if (_disposed || saveState == SaveState.conflict || !hasUnsavedChanges) return;
    final revision = _revision;
    if (!validRevision(revision)) return _setConflict();
    final generation = _editGeneration;
    final snapshot = pages;
    saveState = SaveState.saving;
    _notify();
    try {
      final key = _journalKey ??= await session.journals.journalKey(_master, book.id);
      final result = await session.pages.save(
        userId: _userId,
        journalId: book.id,
        journalKey: key,
        pages: snapshot,
        expectedRevision: revision!,
        readPending: (photo) async {
          final token = photo['pendingUpload'];
          if (token is! String) return null;
          final bytes = await photoBytes(photo);
          return bytes == null ? null : (bytes: bytes, mimeType: (photo['pendingMime'] as String?) ?? 'image/webp');
        },
        onAssetProgress: (done, total) {
          assetProgress = done == total ? null : (done: done, total: total);
          _notify();
        },
      );
      _revision = result.revision;
      _savedGeneration = generation;
      // Edits made while saving keep their place; only attach the new ids.
      pages = [
        for (var i = 0; i < pages.length; i++)
          _attachUploads(i < result.pages.length && pages[i].id != result.pages[i].id && identical(pages[i], snapshot[i])
              ? pages[i].withId(result.pages[i].id)
              : pages[i], result.uploadedTokens),
      ];
      for (final token in result.uploadedTokens.keys) {
        await session.local.deletePendingPhoto(_userId, token);
      }
      assetProgress = null;
      message = null;
      if (hasUnsavedChanges) {
        saveState = SaveState.saving;
        await _writeDraft(pendingSync: true);
        _scheduleSave();
      } else {
        saveState = SaveState.saved;
        await session.local.deleteDraft(_userId, book.id);
      }
    } catch (error) {
      assetProgress = null;
      _handleSaveError(error);
      await _writeDraft(pendingSync: true);
    }
    _notify();
  }

  JournalPage _attachUploads(JournalPage page, Map<String, String> uploaded) {
    if (uploaded.isEmpty || !page.photos.any((p) => uploaded.containsKey(p['pendingUpload']))) return page;
    return page.copyWith((data) {
      for (final photo in (data['photos'] as List).cast<Map>()) {
        final asset = uploaded[photo['pendingUpload']];
        if (asset == null) continue;
        photo['assetId'] = asset;
        photo.remove('pendingUpload');
        photo.remove('pendingMime');
      }
    });
  }

  void _handleSaveError(Object error) {
    if (error is JournalSyncConflictException) return _setConflict();
    if (error is JournalStorageLimitException) {
      saveState = SaveState.error;
      message = error.message;
    } else if (isOfflineError(error)) {
      saveState = SaveState.offline;
      message = 'Offline: changes are safe on this phone';
    } else {
      saveState = SaveState.error;
      message = error is JournalException ? error.message : 'Cloud sync could not finish. Your local draft is safe.';
    }
  }

  void _setConflict() {
    saveState = SaveState.conflict;
    message = syncConflictMessage;
    _notify();
  }

  /// Retry after an offline or error state.
  Future<void> retry() async {
    if (saveState == SaveState.conflict) return;
    saveState = SaveState.saving;
    _notify();
    await saveNow();
  }

  /// Conflict option 1: save this draft as a new journal. Photos are
  /// decrypted and re-encrypted under the new journal's own key.
  Future<Book> keepBothVersions(String copySuffix) async {
    final copyPages = <JournalPage>[];
    for (final page in pages) {
      final photos = <Map<String, dynamic>>[];
      for (final photo in page.photos) {
        if (photo['pendingUpload'] is String) {
          photos.add(photo);
          continue;
        }
        final bytes = await photoBytes(photo);
        if (bytes == null) {
          throw JournalException(
              'The separate copy could not be completed because some images are unavailable. Your original draft is still safe.');
        }
        final token = await session.local.savePendingPhoto(_userId, _master, bytes);
        _pendingBytes[token] = bytes;
        photos.add({...photo, 'pendingUpload': token, 'pendingMime': 'image/webp'}..remove('assetId'));
      }
      // Page ids are global keys, so the copy gets fresh ones.
      copyPages.add(JournalPage(id: _newId(), data: {...page.data, 'photos': photos}));
    }
    final copy = await session.journals.create(
      _userId,
      _master,
      book.copyWith(title: '${book.title} ($copySuffix)'),
    );
    final key = await session.journals.journalKey(_master, copy.id);
    final saved = await session.pages.save(
      userId: _userId,
      journalId: copy.id,
      journalKey: key,
      pages: copyPages,
      expectedRevision: 0,
      readPending: (photo) async {
        final bytes = await photoBytes(photo);
        return bytes == null ? null : (bytes: bytes, mimeType: (photo['pendingMime'] as String?) ?? 'image/webp');
      },
    );
    for (final token in saved.uploadedTokens.keys) {
      await session.local.deletePendingPhoto(_userId, token);
    }
    await discardDraftAndReload();
    return copy;
  }

  /// Conflict option 2: drop the local draft and open the cloud version.
  Future<void> discardDraftAndReload() async {
    _debounce?.cancel();
    await session.local.deleteDraft(_userId, book.id);
    _editGeneration = _savedGeneration = 0;
    saveState = SaveState.loading;
    message = null;
    _notify();
    await open();
  }

  String _newId() => const Uuid().v4();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    // Flush a pending autosave; the encrypted draft is already on disk.
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      unawaited(_saveOnce());
    }
    _disposed = true;
    super.dispose();
  }
}
