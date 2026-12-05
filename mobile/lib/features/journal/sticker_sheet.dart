import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/theme/tokens.dart';

const stickerChoices = [
  '🌼', '🎀', '🌸', '🌷', '🌿', '🍀', '🌙', '⭐', '☀️', '🌈', '☁️', '❄️',
  '💌', '💖', '💛', '💚', '💙', '💜', '✨', '🦋', '🐝', '🐞', '🍓', '🍒',
  '🍋', '☕', '🍰', '🧁', '📚', '✏️', '📷', '🎧', '🎨', '🕯️', '🧸', '🎈',
];

Future<String?> showStickerSheet(BuildContext context) => showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.s2, 0, Space.s2, Space.s2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(context.t('Add sticker'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Space.s2),
            GridView.count(
              shrinkWrap: true,
              crossAxisCount: 6,
              mainAxisSpacing: Space.s1,
              crossAxisSpacing: Space.s1,
              children: [
                for (final s in stickerChoices)
                  Semantics(
                    button: true,
                    label: s,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.control),
                      onTap: () => Navigator.pop(context, s),
                      child: Center(child: Text(s, style: const TextStyle(fontSize: 28))),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      ),
    );
