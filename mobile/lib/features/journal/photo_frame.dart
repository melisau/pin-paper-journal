import 'package:material_ui/material_ui.dart';

/// Frame looks for a placed photo. Stored as `frameStyle` next to the web's
/// `framed` flag: `framed: false` means no frame, `framed: true` without a
/// `frameStyle` is the classic white photo-print frame (what the web draws).
const photoFrameStyles = ['polaroid', 'thin', 'tape', 'film'];

/// The frame the photo shows, or null when it has none.
String? photoFrameStyle(Map<String, dynamic> photo) {
  if (photo['framed'] != true) return null;
  final style = photo['frameStyle'];
  return style is String && photoFrameStyles.contains(style) ? style : 'polaroid';
}

class PhotoFrame extends StatelessWidget {
  const PhotoFrame({super.key, required this.style, required this.width, required this.child, this.round = false});

  final String style;
  final double width;
  final bool round;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const shadow = [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))];
    final radius = BorderRadius.circular(round ? width : 3);
    switch (style) {
      case 'thin':
        return Container(
          padding: EdgeInsets.all(width * .035),
          decoration: BoxDecoration(color: Colors.white, borderRadius: radius, boxShadow: shadow),
          child: child,
        );
      case 'tape':
        return Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          Container(
            padding: EdgeInsets.all(width * .04),
            decoration: BoxDecoration(color: Colors.white, borderRadius: radius, boxShadow: shadow),
            child: child,
          ),
          Positioned(
            top: -width * .05,
            child: Transform.rotate(
              angle: -.05,
              child: Container(width: width * .32, height: width * .1, color: const Color(0xFFE8D9B0).withValues(alpha: .8)),
            ),
          ),
        ]);
      case 'film':
        return Container(
          padding: EdgeInsets.symmetric(horizontal: width * .06, vertical: width * .045),
          decoration: BoxDecoration(color: const Color(0xFF26211F), borderRadius: BorderRadius.circular(round ? width : 4), boxShadow: shadow),
          child: child,
        );
      default:
        return Container(
          padding: EdgeInsets.fromLTRB(width * .05, width * .05, width * .05, width * .14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: radius, boxShadow: shadow),
          child: child,
        );
    }
  }
}
