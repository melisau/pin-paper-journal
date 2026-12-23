import 'package:material_ui/material_ui.dart';

/// Draws a still, decorative [child] once and then shows that picture, so
/// gradients, textures and shadows cost next to nothing while a page turns.
///
/// Only for things that never move by themselves. The picture is made again
/// when the size or [version] changes, and when the app comes back to the
/// front, because phones may drop such pictures in the background.
class Baked extends StatefulWidget {
  const Baked({super.key, this.version, this.images = const [], required this.child});

  /// Whatever the look of [child] depends on, such as a colour.
  final Object? version;

  /// Pictures [child] uses. It is drawn directly until they are loaded.
  final List<ImageProvider> images;
  final Widget child;

  @override
  State<Baked> createState() => _BakedState();
}

class _BakedState extends State<Baked> {
  final _snapshot = SnapshotController();
  late final AppLifecycleListener _lifecycle;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _snapshot.clear);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _start();
  }

  Future<void> _start() async {
    var complete = true;
    await Future.wait([
      for (final image in widget.images) precacheImage(image, context, onError: (_, _) => complete = false),
    ]);
    if (mounted && complete) _snapshot.allowSnapshotting = false;
  }

  @override
  void didUpdateWidget(Baked old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version) _snapshot.clear();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SnapshotWidget(controller: _snapshot, mode: SnapshotMode.permissive, autoresize: true, child: widget.child),
      );
}
