import 'dart:ui' as ui;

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
    required this.onRename,
    required this.onCreate,
    this.onSelected,
  });

  final List<Book> books;
  final void Function(Book book) onOpen;
  final void Function(Book book) onManage;
  final void Function(Book book) onRename;
  final VoidCallback onCreate;

  /// The centred journal, or null on the new-journal slot.
  final void Function(Book? book)? onSelected;

  @override
  State<ShelfView> createState() => _ShelfViewState();
}

class _ShelfViewState extends State<ShelfView> {
  static const _fraction = .58;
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
        // The carved plank is the same picture the web shelf uses, full width.
        final plankHeight = constraints.maxWidth * _Plank.ratio;
        final baseline = plankHeight * .78;
        final pageHeight = bookHeight + plankHeight;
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
                    bottom: 0,
                    child: _Plank(dark: dark),
                  ),
                  PageView.builder(
                    controller: _controller,
                    itemCount: count,
                    clipBehavior: Clip.none,
                    onPageChanged: (i) {
                      setState(() => _current = i);
                      widget.onSelected?.call(i < widget.books.length ? widget.books[i] : null);
                    },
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
                            padding: EdgeInsets.only(bottom: baseline),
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
                      child: InkWell(
                        key: const ValueKey('shelf-rename'),
                        borderRadius: BorderRadius.circular(Radii.control),
                        onTap: () => widget.onRename(selected),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.s1),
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
                          if (selected.shownLabel.isNotEmpty)
                            Text(
                              selected.shownLabel,
                              style: theme.textTheme.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                        ),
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
      child: LayoutBuilder(
        builder: (context, box) {
          final k = box.maxWidth / 190;
          final cover = CoverImage(
            cover: book.cover,
            tone: book.tone,
            title: book.title,
          );
          // Same soft drop shadow as the web cover:
          // drop-shadow(7px 12px 9px #493c3038).
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Transform.translate(
                  offset: Offset(7 * k, 12 * k),
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: 4.5 * k,
                      sigmaY: 4.5 * k,
                    ),
                    child: ColorFiltered(
                      colorFilter: const ColorFilter.mode(
                        Color(0x55493C30),
                        BlendMode.srcIn,
                      ),
                      child: cover,
                    ),
                  ),
                ),
              ),
              cover,
            ],
          );
        },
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

  /// Height over width of assets/branding/library-shelf.webp.
  static const ratio = 112 / 1448;

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/branding/library-shelf.webp',
      width: double.infinity,
      fit: BoxFit.fitWidth,
      excludeFromSemantics: true,
    );
    // Same wood in both themes, just a little dimmer in the dark one.
    return dark
        ? ColorFiltered(
            colorFilter: const ColorFilter.mode(
              Color(0xFFC8C8C8),
              BlendMode.modulate,
            ),
            child: image,
          )
        : image;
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
