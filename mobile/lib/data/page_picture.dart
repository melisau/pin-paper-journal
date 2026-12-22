/// A page that is one picture from edge to edge, like a cover. The picture is an
/// ordinary photo with `fullPage: true` (SHARED_CONTRACT.md §4, web:
/// lib/page-picture.ts), so it is encrypted, uploaded and saved like every other
/// photo. What was written on the page is kept, only not shown.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'journal_page.dart';

const maxPictureZoom = 3.0;
const _lightInk = '#fdf8ee', _darkInk = '#2a211c';

const pictureCaptions = {'none': 'No words', 'title': 'Large title', 'label': 'Label'};

/// Pictures that come with the app (drawn for it), in assets/pictures.
const readyPictures = <({String id, String name, String ink})>[
  (id: 'bay', name: 'Bay', ink: '#1f3947'),
  (id: 'night', name: 'Night', ink: _lightInk),
  (id: 'marbled', name: 'Marbled', ink: _darkInk),
];

const _pictureFields = ['fullPage', 'focusX', 'focusY', 'zoom', 'caption', 'captionColor'];

/// How a page picture lies on the page.
class PagePicture {
  PagePicture(this.photo);

  final Map<String, dynamic> photo;

  double get focusX => numOr(photo['focusX'], 50).clamp(0, 100).toDouble();
  double get focusY => numOr(photo['focusY'], 50).clamp(0, 100).toDouble();
  double get zoom => numOr(photo['zoom'], 1).clamp(1, maxPictureZoom).toDouble();
  String get caption => pictureCaptions.containsKey(photo['caption']) ? photo['caption'] as String : 'none';

  /// Colour of the words on the picture.
  String get ink {
    if (caption == 'label') return _darkInk;
    final own = photo['captionColor'];
    return own is String ? own : _lightInk;
  }
}

PagePicture? pagePicture(JournalPage page) {
  final photo = page.photos.where((p) => p['fullPage'] == true).firstOrNull;
  return photo == null ? null : PagePicture(photo);
}

List<Map<String, dynamic>> loosePhotos(JournalPage page) => [
      for (final photo in page.photos)
        if (photo['fullPage'] != true) photo,
    ];

Iterable<Map<dynamic, dynamic>> _photosOf(Map<String, dynamic> data) => (data['photos'] as List? ?? const []).whereType<Map>();

/// Makes one photo the whole page. The previous picture lies on the page again.
void fillPageWith(Map<String, dynamic> data, Object id, {String? ink}) {
  for (final photo in _photosOf(data)) {
    if (photo['id'] == id) {
      final caption = photo['caption'] ?? 'none';
      _set(photo, {'locked': false, 'fullPage': true, 'focusX': 50, 'focusY': 50, 'zoom': 1, 'caption': caption});
      if (ink != null) photo['captionColor'] = ink;
    } else if (photo['fullPage'] == true) {
      _loosen(photo);
    }
  }
}

/// A picture chosen for the whole page replaces the one that was there.
void replacePagePicture(Map<String, dynamic> data, Map<String, dynamic> source, {String? ink}) {
  final page = JournalPage(id: '', data: data);
  final previous = pagePicture(page);
  final id = JournalPage.nextId(page.photos);
  data['photos'] = <dynamic>[
    {
      'id': id,
      // Where it lies when it is turned back into a photo, and what older apps show.
      'x': 16,
      'y': 14,
      'rotation': 0,
      'framed': false,
      'z': 0,
      'size': 380,
      'shape': 'square',
      if (previous != null) 'caption': previous.caption,
      ...source,
    },
    ...loosePhotos(page),
  ];
  fillPageWith(data, id, ink: ink);
}

void editPagePicture(Map<String, dynamic> data, Map<String, dynamic> changes) =>
    _photosOf(data).where((p) => p['fullPage'] == true).forEach((photo) => _set(photo, changes));

/// Turns the page picture back into a photo that lies on the page.
void loosenPagePicture(Map<String, dynamic> data) => _photosOf(data).where((p) => p['fullPage'] == true).forEach(_loosen);

void removePagePicture(Map<String, dynamic> data) => data['photos'] = <dynamic>[...loosePhotos(JournalPage(id: '', data: data))];

void _set(Map<dynamic, dynamic> photo, Map<String, dynamic> changes) => changes.forEach((key, value) => photo[key] = value);

void _loosen(Map<dynamic, dynamic> photo) => photo.removeWhere((key, _) => _pictureFields.contains(key));

/// New focus after dragging the picture by [delta]: it follows the finger and
/// stops at its edges. Same rule as `movePicture` on the web.
({double x, double y}) movedFocus(PagePicture picture, {required ui.Size page, required ui.Size image, required ui.Offset delta}) {
  final scale = math.max(page.width / image.width, page.height / image.height) * picture.zoom;
  double along(double focus, double moved, double hidden) => hidden < 1 ? focus : (focus - moved / hidden * 100).clamp(0, 100).toDouble();
  return (
    x: along(picture.focusX, delta.dx, image.width * scale - page.width),
    y: along(picture.focusY, delta.dy, image.height * scale - page.height),
  );
}

/// Dark or light words, from the RGBA pixels behind them.
String inkFor(Uint8List pixels) {
  if (pixels.isEmpty) return _lightInk;
  var sum = 0.0;
  for (var i = 0; i + 2 < pixels.length; i += 4) {
    sum += pixels[i] * .299 + pixels[i + 1] * .587 + pixels[i + 2] * .114;
  }
  return sum / (pixels.length / 4) > 140 ? _darkInk : _lightInk;
}

/// Reads the upper part of a picture, where the title stands.
Future<String> captionInk(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 24);
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData();
    final rows = math.max(1, (image.height * .4).round()), end = rows * image.width * 4;
    image.dispose();
    codec.dispose();
    if (data == null) return _lightInk;
    return inkFor(Uint8List.sublistView(data, 0, math.min(end, data.lengthInBytes)));
  } catch (_) {
    return _lightInk;
  }
}
