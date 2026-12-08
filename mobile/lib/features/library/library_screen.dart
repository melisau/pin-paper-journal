import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../data/journal_repository.dart';
import '../../state/session_controller.dart';
import '../../widgets/brand_header.dart';
import '../../widgets/cover_image.dart';
import '../journal/journal_screen.dart';
import '../settings/settings_sheet.dart';
import 'journal_form_sheet.dart';
import 'library_deck.dart';
import 'shelf_view.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

const _viewKey = 'scraply-library-view:v1';

class _LibraryScreenState extends State<LibraryScreen> {
  List<Book>? _books;

  /// The standalone vision board, once it exists. Not shown on the shelf.
  Book? _board;
  ({int used, int quota})? _usage;
  Object? _error;
  List<PendingCleanup> _cleanups = const [];
  bool _cleaning = false;
  bool _shelf = true;

  /// Journal centred on the shelf (new-journal slot: none).
  String? _selectedId;
  bool _onNewSlot = false;

  @override
  void initState() {
    super.initState();
    _load();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _shelf = p.getString(_viewKey) != 'grid');
    });
  }

  Future<void> _load() async {
    final session = SessionScope.read(context);
    setState(() => _error = null);
    try {
      final all = await session.journals.list(session.masterKey);
      if (!mounted) return;
      setState(() {
        _board = all.where((b) => b.isBoard).firstOrNull;
        _books = all.where((b) => !b.isBoard).toList();
      });
      final usage = await session.journals.storageUsage();
      if (mounted) setState(() => _usage = usage);
      final cleanups = await session.journals.pendingCleanups().catchError((_) => <PendingCleanup>[]);
      if (mounted) setState(() => _cleanups = cleanups);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _retryCleanup() async {
    final session = SessionScope.read(context);
    setState(() => _cleaning = true);
    try {
      for (final job in _cleanups) {
        await session.journals.retryCleanup(job);
      }
      final usage = await session.journals.storageUsage();
      if (mounted) {
        setState(() {
          _cleanups = const [];
          _usage = usage;
        });
      }
    } catch (error) {
      if (mounted) _snack(friendlyError(context, error));
    } finally {
      if (mounted) setState(() => _cleaning = false);
    }
  }

  Future<void> _create() async {
    final session = SessionScope.read(context);
    final draft = await showJournalForm(context, initialCover: Book.defaultCover);
    if (draft == null || !mounted) return;
    try {
      final book = await session.journals.create(session.userId!, session.masterKey, draft);
      if (!mounted) return;
      setState(() => _books = [...?_books, book]);
    } catch (error) {
      if (mounted) _snack(friendlyError(context, error));
    }
  }

  /// The vision board stands on its own, outside every journal. It is created
  /// the first time it is opened.
  Future<void> _openBoard() async {
    final session = SessionScope.read(context);
    try {
      _board ??= await session.journals.createBoard(session.userId!, session.masterKey);
    } catch (error) {
      if (mounted) _snack(friendlyError(context, error));
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => JournalScreen(book: _board!, board: true)));
    if (mounted) _load();
  }

  Future<void> _open(Book book, {JournalStart? start, String? pageId}) async {
    if (start == JournalStart.vision) return _openBoard();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => JournalScreen(book: book, start: start, startPageId: pageId)));
    if (mounted) _load();
  }

  Book? _selectedBook(List<Book> books) {
    if (_onNewSlot || books.isEmpty) return null;
    return books.firstWhere((b) => b.id == _selectedId, orElse: () => books.first);
  }

  Future<void> _rename(Book book) async {
    final session = SessionScope.read(context);
    try {
      final edited = await showJournalForm(context, existing: book);
      if (edited == null) return;
      await session.journals.update(session.masterKey, edited);
      if (mounted) setState(() => _books = [for (final b in _books!) b.id == book.id ? edited : b]);
    } catch (error) {
      if (mounted) _snack(friendlyError(context, error));
    }
  }

  Future<void> _manage(Book book) async {
    final session = SessionScope.read(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: Text(context.t('Rename')), onTap: () => Navigator.pop(context, 'rename')),
          ListTile(
            leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
            title: Text(context.t('Delete journal'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    try {
      if (action == 'rename') {
        await _rename(book);
      } else if (action == 'delete' && await _confirmDelete(book)) {
        await session.journals.delete(book.id);
        await session.local.deleteDraft(session.userId!, book.id);
        if (mounted) setState(() => _books = _books!.where((b) => b.id != book.id).toList());
      }
    } catch (error) {
      if (mounted) _snack(friendlyError(context, error));
    }
  }

  Future<bool> _confirmDelete(Book book) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${context.t('Delete journal')}: ${book.title}'),
          content: Text(context.t('This deletes every page and photo in this journal on all your devices.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Cancel'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.t('Delete')),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _setShelf(bool shelf) async {
    setState(() => _shelf = shelf);
    (await SharedPreferences.getInstance()).setString(_viewKey, shelf ? 'shelf' : 'grid');
  }

  Widget _shelfWithDeck(List<Book> books) {
    final selected = _selectedBook(books);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.s8 + Space.s4),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.max, children: [
        ShelfView(
          books: books,
          onOpen: _open,
          onManage: _manage,
          onRename: _rename,
          onCreate: _create,
          onSelected: (book) => setState(() {
            _onNewSlot = book == null;
            _selectedId = book?.id;
          }),
        ),
        const SizedBox(height: Space.s2),
        if (selected != null)
          LibraryDeck(onStart: (start) => _open(selected, start: start)),
      ]),
    );
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final books = _books;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('Your journals')),
        actions: [
          if (books != null && books.isNotEmpty)
            IconButton(
              key: const ValueKey('view-toggle'),
              tooltip: context.t(_shelf ? 'Grid view' : 'Shelf view'),
              icon: Icon(_shelf ? Icons.grid_view_rounded : Icons.view_carousel_outlined),
              onPressed: () => _setShelf(!_shelf),
            ),
          IconButton(
            tooltip: context.t('Settings'),
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showSettingsSheet(context),
          ),
          const SizedBox(width: Space.s1),
        ],
      ),
      floatingActionButton: books == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: Text(context.t('New journal')),
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          key: const ValueKey('library-list'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (SessionScope.of(context).recoveryUnconfirmed)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s2),
                sliver: SliverToBoxAdapter(child: _RecoveryReminder()),
              ),
            if (_cleanups.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s2),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    key: const ValueKey('pending-cleanup'),
                    padding: const EdgeInsets.all(Space.s2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(Radii.card),
                      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(context.t('Encrypted files are waiting for cleanup'), style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: Space.half),
                      Text(context.t('A deleted journal still has encrypted files in storage. Retry cleanup to release that space.'),
                          style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: Space.s1),
                      FilledButton(
                        key: const ValueKey('retry-cleanup'),
                        onPressed: _cleaning ? null : _retryCleanup,
                        child: Text(context.t(_cleaning ? 'Retrying…' : 'Retry cleanup')),
                      ),
                    ]),
                  ),
                ),
              ),
            if (_usage != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s2),
                sliver: SliverToBoxAdapter(child: _StorageBar(used: _usage!.used, quota: _usage!.quota)),
              ),
            if (_error != null && books == null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(Space.s3),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    InlineMessage(text: friendlyError(context, _error!)),
                    const SizedBox(height: Space.s2),
                    OutlinedButton(onPressed: _load, child: Text(context.t('Try again'))),
                  ]),
                ),
              )
            else if (books == null)
              const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
            else if (books.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: Center(child: FirstJournalCard(onCreate: _create)))
            else if (_shelf)
              SliverLayoutBuilder(
                builder: (context, constraints) => SliverToBoxAdapter(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.remainingPaintExtent),
                    child: _shelfWithDeck(books),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s8 + Space.s4),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 200,
                    mainAxisSpacing: Space.s3,
                    crossAxisSpacing: Space.s2,
                    childAspectRatio: 190 / (270 + 56),
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _JournalTile(key: ValueKey('journal-card-$i'), book: books[i], onOpen: () => _open(books[i]), onManage: () => _manage(books[i])),
                    childCount: books.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _JournalTile extends StatelessWidget {
  const _JournalTile({super.key, required this.book, required this.onOpen, required this.onManage});

  final Book book;
  final VoidCallback onOpen;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '${context.t('Journal')}: ${book.title}',
      child: InkWell(
        onTap: onOpen,
        onLongPress: onManage,
        borderRadius: BorderRadius.circular(Radii.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Center(child: CoverImage(cover: book.cover, tone: book.tone, title: book.title))),
            const SizedBox(height: Space.s1),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(book.title, style: theme.textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (book.shownLabel.isNotEmpty)
                    Text(book.shownLabel, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              IconButton(
                tooltip: context.t('Settings'),
                icon: const Icon(Icons.more_vert, size: Sizes.iconMd),
                onPressed: onManage,
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Shown while a recovery code was never confirmed as saved (web: RecoveryReminder).
class _RecoveryReminder extends StatelessWidget {
  const _RecoveryReminder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('recovery-reminder'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Space.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.key_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: Space.s1),
                Expanded(child: Text(context.t('Save a recovery code'), style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: Space.s1),
            Text(
              context.t(
                'You have not confirmed saving your recovery code. Without it, a forgotten password means losing your journals. Create a new one and keep it safe.',
              ),
              style: theme.textTheme.bodySmall,
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => showNewRecoveryCodeDialog(context),
                child: Text(context.t('Create recovery code')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String formatStorage(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(bytes < 10240 ? 1 : 0)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

class _StorageBar extends StatelessWidget {
  const _StorageBar({required this.used, required this.quota});

  final int used;
  final int quota;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ratio = quota == 0 ? 0.0 : (used / quota).clamp(0.0, 1.0);
    final color = ratio > .9 ? theme.colorScheme.error : theme.colorScheme.primary;
    return Semantics(
      label: '${context.t('Storage')}: ${formatStorage(used)} ${context.t('of')} ${formatStorage(quota)}',
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(context.t('Storage'), style: theme.textTheme.labelMedium),
            const Spacer(),
            Text('${formatStorage(used)} ${context.t('of')} ${formatStorage(quota)}', style: theme.textTheme.bodySmall),
          ]),
          const SizedBox(height: Space.s1),
          ClipRRect(
            borderRadius: BorderRadius.circular(Radii.pill),
            child: LinearProgressIndicator(value: ratio, minHeight: 6, color: color, backgroundColor: theme.colorScheme.surfaceContainerHighest),
          ),
        ]),
      ),
    );
  }
}
