/// First-launch intro: four swipeable screens, then sign-in or sign-up.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import 'onboarding_art.dart';

class OnboardingSlide {
  const OnboardingSlide({required this.title, required this.body, required this.art});

  final String title;
  final String body;
  final OnboardingArtKind art;
}

const onboardingSlides = <OnboardingSlide>[
  OnboardingSlide(
    title: 'Your memories, on paper again',
    body: 'A digital bullet journal that feels like real paper, with pages, washi tape and covers you choose.',
    art: OnboardingArtKind.journal,
  ),
  OnboardingSlide(
    title: 'Pin photos, stickers and little joys',
    body: 'Add photos and stickers, pick a template for your day and keep a list of the little joys.',
    art: OnboardingArtKind.photos,
  ),
  OnboardingSlide(
    title: 'Dream it, then pin it',
    body: 'Build a vision board with goal cards, collage layouts and affirmations on a cork board.',
    art: OnboardingArtKind.visionBoard,
  ),
  OnboardingSlide(
    title: 'Only you can read it',
    body: 'Every page is encrypted on your device before it is saved. One account on web and mobile.',
    art: OnboardingArtKind.privacy,
  ),
];

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onFinish, this.onLanguageChanged});

  /// Called once with true for "Create account", false for sign-in or skip.
  final ValueChanged<bool> onFinish;

  /// Shows an EN/TR toggle when set.
  final ValueChanged<AppLanguage>? onLanguageChanged;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;
  bool _finished = false;

  bool get _isLast => _index == onboardingSlides.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _finish(bool signup) {
    if (_finished) return;
    _finished = true;
    widget.onFinish(signup);
  }

  void _goTo(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(index, duration: Motion.panel * 1.5, curve: Motion.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppColors.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final total = onboardingSlides.length;
    return Scaffold(
      body: CustomPaint(
        painter: _DotGridPainter(palette.primary.withValues(alpha: theme.brightness == Brightness.dark ? .10 : .08)),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.s2, Space.s1, Space.s1, 0),
                    child: SizedBox(
                      height: Sizes.controlLg,
                      child: Row(
                        children: [
                          _BrandMark(color: palette.primary),
                          const SizedBox(width: Space.s1),
                          Flexible(
                            child: Text('Pin & Paper',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall?.copyWith(color: palette.primary)),
                          ),
                          const Spacer(),
                          if (widget.onLanguageChanged != null) _LanguageToggle(onChanged: widget.onLanguageChanged!),
                          AnimatedOpacity(
                            opacity: _isLast ? 0 : 1,
                            duration: Motion.fast,
                            child: TextButton(
                              key: const ValueKey('onboarding-skip'),
                              onPressed: _isLast ? null : () => _finish(false),
                              child: Text(context.t('Skip')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      key: const ValueKey('onboarding-pages'),
                      controller: _pages,
                      itemCount: total,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (context, i) => AnimatedBuilder(
                        animation: _pages,
                        builder: (context, _) {
                          final page = _pages.hasClients && _pages.position.haveDimensions ? _pages.page ?? 0 : _index.toDouble();
                          final shift = reduceMotion ? 0.0 : (i - page).clamp(-1.0, 1.0);
                          return _SlideView(slide: onboardingSlides[i], shift: shift, index: i, total: total);
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.s3, Space.s2, Space.s3, Space.s3),
                    child: AnimatedSwitcher(
                      duration: reduceMotion ? Duration.zero : Motion.panel,
                      switchInCurve: Motion.easeOut,
                      switchOutCurve: Motion.easeIn,
                      child: _isLast
                          ? Column(
                              key: const ValueKey('onboarding-final-actions'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _Dots(count: total, index: _index, onTap: _goTo),
                                const SizedBox(height: Space.s3),
                                FilledButton(
                                  key: const ValueKey('onboarding-signup'),
                                  onPressed: () => _finish(true),
                                  child: Text(context.t('Create account')),
                                ),
                                const SizedBox(height: Space.s1),
                                OutlinedButton(
                                  key: const ValueKey('onboarding-signin'),
                                  onPressed: () => _finish(false),
                                  child: Text(context.t('I already have an account')),
                                ),
                              ],
                            )
                          : Row(
                              key: const ValueKey('onboarding-step-actions'),
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: _Dots(count: total, index: _index, onTap: _goTo),
                                  ),
                                ),
                                if (_index > 0) ...[
                                  IconButton(
                                    tooltip: context.t('Back'),
                                    onPressed: () => _goTo(_index - 1),
                                    icon: const Icon(Icons.arrow_back_rounded),
                                  ),
                                  const SizedBox(width: Space.s1),
                                ],
                                FilledButton.icon(
                                  key: const ValueKey('onboarding-next'),
                                  onPressed: () => _goTo(_index + 1),
                                  icon: const Icon(Icons.arrow_forward_rounded, size: Sizes.iconMd),
                                  iconAlignment: IconAlignment.end,
                                  label: Text(context.t('Next')),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide, required this.shift, required this.index, required this.total});

  final OnboardingSlide slide;
  final double shift;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final step = context.t('Step {current} of {total}').replaceAll('{current}', '${index + 1}').replaceAll('{total}', '$total');
    // Text slides a little slower than the page and fades at the edges.
    final textOpacity = (1 - shift.abs() * 1.4).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final artSize = (constraints.maxHeight * .56).clamp(160.0, 360.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: Space.s3),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox.square(dimension: artSize, child: OnboardingArt(kind: slide.art, shift: shift)),
                const SizedBox(height: Space.s4),
                Opacity(
                  opacity: textOpacity,
                  child: Transform.translate(
                    offset: Offset(shift * 48, 0),
                    child: Semantics(
                      container: true,
                      label: step,
                      child: Column(
                        children: [
                          Text(
                            context.t(slide.title),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(fontSize: 28, height: 36 / 28),
                          ),
                          const SizedBox(height: Space.s1_5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 400),
                            child: Text(
                              context.t(slide.body),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index, required this.onTap});

  final int count;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final step = context.t('Step {current} of {total}');
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          Semantics(
            button: true,
            selected: i == index,
            label: step.replaceAll('{current}', '${i + 1}').replaceAll('{total}', '$count'),
            child: InkResponse(
              onTap: () => onTap(i),
              radius: Sizes.touchTarget / 2,
              child: SizedBox(
                height: Sizes.touchTarget,
                child: Center(
                  child: AnimatedContainer(
                    duration: Motion.panel,
                    curve: Motion.easeOut,
                    margin: const EdgeInsets.symmetric(horizontal: Space.half),
                    width: i == index ? Space.s3 : Space.s1,
                    height: Space.s1,
                    decoration: BoxDecoration(
                      color: i == index ? scheme.primary : scheme.outline.withValues(alpha: .55),
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LanguageToggle extends StatelessWidget {
  const _LanguageToggle({required this.onChanged});

  final ValueChanged<AppLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    final language = L10n.of(context);
    final scheme = Theme.of(context).colorScheme;
    Widget option(AppLanguage value, String label) {
      final selected = language == value;
      return Semantics(
        button: true,
        selected: selected,
        label: value == AppLanguage.en ? 'English' : 'Türkçe',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.pill),
          onTap: selected ? null : () => onChanged(value),
          child: AnimatedContainer(
            duration: Motion.fast,
            constraints: const BoxConstraints(minWidth: Sizes.touchTarget, minHeight: Sizes.controlSm),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: Space.s1),
            decoration: BoxDecoration(
              color: selected ? scheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: selected ? scheme.onPrimary : scheme.onSurfaceVariant),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('onboarding-language'),
      padding: const EdgeInsets.all(Space.half / 2),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [option(AppLanguage.en, 'EN'), option(AppLanguage.tr, 'TR')]),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: Sizes.controlSm,
        height: Sizes.controlSm,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.control)),
        child: Icon(Icons.menu_book_rounded, size: Sizes.iconMd, color: Theme.of(context).colorScheme.onPrimary),
      );
}

/// The faint dotted paper grid also used behind the web screens.
class _DotGridPainter extends CustomPainter {
  _DotGridPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (double y = Space.s1; y < size.height; y += Space.s2) {
      for (double x = Space.s1; x < size.width; x += Space.s2) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGridPainter oldDelegate) => oldDelegate.color != color;
}
