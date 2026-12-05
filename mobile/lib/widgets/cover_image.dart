import 'package:material_ui/material_ui.dart';

import '../core/theme/tokens.dart';
import '../data/journal_page.dart';

/// Tone colours for journals without a cover image (web `Book.tone`).
const toneColors = <String, Color>{
  'rose': Color(0xFFDF9B9B),
  'sage': Color(0xFF76947A),
  'blue': Color(0xFF7897B5),
  'butter': Color(0xFFC39B43),
  'lilac': Color(0xFF907BA6),
};

/// A journal cover in the shared 190:270 frame.
class CoverImage extends StatelessWidget {
  const CoverImage({super.key, required this.cover, required this.tone, this.title});

  final String? cover;
  final String tone;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final image = cover;
    return AspectRatio(
      aspectRatio: 190 / 270,
      child: image != null
          ? Image.asset('assets/covers/$image.webp', fit: BoxFit.contain, semanticLabel: title)
          : DecoratedBox(
              decoration: BoxDecoration(
                color: toneColors[tone] ?? toneColors['rose'],
                borderRadius: BorderRadius.circular(Radii.control),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(Space.s1_5),
                  child: Text(
                    title ?? '',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ),
    );
  }
}

String defaultCoverFor(int index) => Book.covers[index % Book.covers.length];
