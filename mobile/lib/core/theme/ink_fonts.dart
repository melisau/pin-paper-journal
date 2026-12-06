/// Page fonts. The web's `font` field names five looks (components/journal-editor
/// tool-drawer "Writing style"); mobile bundles open fonts for them, see
/// assets/fonts/README.md.
library;


import 'package:flutter/painting.dart';

const pageFonts = ['hand', 'ink', 'serif', 'sans', 'mono'];

const pageFontLabels = {
  'hand': 'Handwritten',
  'ink': 'Artistic ink',
  'serif': 'Classic serif',
  'sans': 'Clean sans',
  'mono': 'Typewriter',
};

String inkFamily(String font) => switch (font) {
      'ink' => 'ScraplyInk',
      'serif' => 'ScraplySerif',
      'sans' => 'ScraplySans',
      'mono' => 'ScraplyMono',
      _ => 'ScraplyHand', // "hand" and any font name a newer web adds
    };

/// Text style for [font] at [size] pixels, like the web's `.font-*` rules.
/// [weight] applies to the fonts that have bold or variable weights.
TextStyle inkStyle(String font, double size, Color color, {FontWeight? weight, double height = 1.45}) {
  final ink = font == 'ink';
  final w = weight ?? (ink ? FontWeight.w500 : null);
  return TextStyle(
    fontFamily: inkFamily(font),
    fontSize: size,
    color: color,
    height: height,
    fontWeight: w,
    // Dancing Script, Gelasio and Arimo are variable fonts: ask for the weight on the axis.
    fontVariations: w == null || font == 'hand' || font == 'mono' ? null : [FontVariation('wght', w.value.toDouble())],
    letterSpacing: ink ? size * .025 : null,
  );
}
