import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../data/journal_page.dart';
import '../../widgets/cover_image.dart';

/// One wooden shelf the reader swipes sideways. The centred journal is a
/// little larger, its neighbours peek in from both sides, and the last slot
/// is an empty place for a new journal.
class ShelfView extends StatefulWidget {
  const ShelfView({
    super.key,
    required this.books,
    required this.onOpen,
    required this.onManage,
    required this.onCreate,
  });

  final List<Book> books;
  final void Function(Book book) onOpen;
  final void Function(Book book) onManage;
  final VoidCallback onCreate;

  @override
  State<ShelfView> createState() => _ShelfViewState();
}

class _ShelfViewState extends State<ShelfView> {
  static const _fraction = .5;
  late final PageController _controller = PageController(
    viewportFraction: _fraction,
  );
  int _current = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final count = widget.books.length + 1;
    return LayoutBuilder(
      builder: (context, constraints) {
        final slotWidth = constraints.maxWidth * _fraction;
        final bookWidth = slotWidth - Space.s2;
        final bookHeight = bookWidth * 270 / 190;
        final pageHeight = bookHeight + 24;
        final current = _current.clamp(0, count - 1);
        final selected = current < widget.books.length
            ? widget.books[current]
            : null;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              key: const ValueKey('shelf'),
              height: pageHeight,
              child: Stack(
                children: [
                  // The plank the books stand on.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 20,
                    child: _Plank(dark: dark),
                  ),
                  PageView.builder(
                    controller: _controller,
                    itemCount: count,
                    clipBehavior: Clip.none,
                    onPageChanged: (i) => setState(() => _current = i),
                    itemBuilder: (context, i) => AnimatedBuilder(
                      animation: _controller,
                      builder: (context, child) {
                        final page =
                            _controller.hasClients &&
                                _controller.position.haveDimensions
                            ? _controller.page!
                            : _current.toDouble();
                        final near = (1 - (page - i).abs()).clamp(0.0, 1.0);
                        return Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Transform.scale(
                              scale: .8 + .2 * near,
                              alignment: Alignment.bottomCenter,
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: SizedBox(
                        width: bookWidth,
                        child: i < widget.books.length
                            ? _ShelfBook(
                                key: ValueKey('journal-card-$i'),
                                book: widget.books[i],
                                onOpen: () => widget.onOpen(widget.books[i]),
                                onManage: () =>
                                    widget.onManage(widget.books[i]),
                              )
                            : _NewSlot(onTap: widget.onCreate),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: Sizes.topbar,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (selected != null) ...[
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            selected.title,
                            key: const ValueKey('shelf-title'),
                            style: theme.textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (selected.label.isNotEmpty)
                            Text(
                              selected.label,
                              style: theme.textTheme.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('shelf-manage'),
                      tooltip: context.t('Settings'),
                      icon: const Icon(Icons.more_vert),
                      onPressed: () => widget.onManage(selected),
                    ),
                  ] else
                    Text(
                      context.t('New journal'),
                      key: const ValueKey('shelf-title'),
                      style: theme.textTheme.titleMedium,
                    ),
                ],
              ),
            ),
            _Dots(count: count, current: current),
          ],
        );
      },
    );
  }
}

class _ShelfBook extends StatelessWidget {
  const _ShelfBook({
    super.key,
    required this.book,
    required this.onOpen,
    required this.onManage,
  });

  final Book book;
  final VoidCallback onOpen;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${context.t('Journal')}: ${book.title}',
    child: GestureDetector(
      onTap: onOpen,
      onLongPress: onManage,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.control),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 10,
              offset: Offset(2, 4),
            ),
          ],
        ),
        child: CoverImage(
          cover: book.cover,
          tone: book.tone,
          title: book.title,
        ),
      ),
    ),
  );
}

class _NewSlot extends StatelessWidget {
  const _NewSlot({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: context.t('New journal'),
      child: GestureDetector(
        key: const ValueKey('shelf-new'),
        onTap: onTap,
        child: AspectRatio(
          aspectRatio: 190 / 270,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.control),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: .6),
                width: 2,
              ),
              color: theme.colorScheme.primary.withValues(alpha: .06),
            ),
            child: Icon(
              Icons.add_rounded,
              size: Space.s6,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _Plank extends StatelessWidget {
  const _Plank({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final top = dark ? const Color(0xFF6B5146) : const Color(0xFFD2B59C);
    final front = dark ? const Color(0xFF4E3A33) : const Color(0xFFA98467);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: 8, color: top),
        Container(
          height: 14,
          decoration: BoxDecoration(
            color: front,
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 8,
                offset: Offset(0, 4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    if (count > 12) return const SizedBox.shrink();
    final color = Theme.of(context).colorScheme.primary;
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: Motion.fast,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == current ? 16 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == current ? color : color.withValues(alpha: .3),
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
            ),
        ],
      ),
    );
  }
}
