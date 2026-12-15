/// One journal page. Wraps the decrypted JSON map so that fields this app
/// does not know about round-trip unchanged (SHARED_CONTRACT.md §4).
library;

import 'package:uuid/uuid.dart';

const _uuid = Uuid();

String todayIso() => isoDate(DateTime.now());

/// A calendar day as the shared `YYYY-MM-DD` page date (SHARED_CONTRACT.md §4).
/// Uses the day as the person sees it on their own calendar, never UTC.
String isoDate(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// Reads a `YYYY-MM-DD` page date; null when the value is empty or not a real day.
DateTime? parseIsoDate(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim());
  if (match == null) return null;
  final year = int.parse(match.group(1)!), month = int.parse(match.group(2)!), day = int.parse(match.group(3)!);
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day ? date : null;
}

final _uuidV4 = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$', caseSensitive: false);

const defaultTemplateTitles = {
  'free': '',
  'habit': 'Habit tracker',
  'mood': 'Mood tracker',
  'weekly': 'Weekly plan',
  'todo': 'To-do list',
  'vision': 'Vision board',
};

/// Fields that exist only on a device and are never written to the server.
const _deviceOnlyPhotoFields = {'src', 'loadError', 'pendingUpload', 'pendingMime'};

class JournalPage {
  JournalPage({required this.id, required Map<String, dynamic> data}) : data = _deepCopy(data);

  /// Page id: always a UUID v4 once saved.
  final String id;

  /// The decrypted payload, including fields unknown to this app.
  final Map<String, dynamic> data;

  factory JournalPage.blank(int pageNumber, {JournalPage? styleFrom}) {
    final style = styleFrom?.data ?? const {};
    return JournalPage(id: _uuid.v4(), data: {
      'pageName': 'Page $pageNumber',
      'pageDate': todayIso(),
      'title': 'A fresh page…',
      'note': '',
      'placed': <dynamic>[],
      'photos': <dynamic>[],
      'freeTexts': <dynamic>[],
      'template': 'free',
      'templateTitle': '',
      'templateBackground': true,
      'templateBorderColor': '#cdbfb1',
      'trackerChecks': <dynamic>[],
      'todoItems': <dynamic>[],
      'moodEntries': <dynamic>[],
      'weeklyNotes': <dynamic>[],
      'templateLayout': {'x': 12, 'y': 31, 'width': 79, 'height': 57},
      'joys': <dynamic>[],
      'joysVisible': true,
      'joyLocked': false,
      'joyPosition': {'x': 53, 'y': 61},
      'joyTitle': 'little joys',
      'joyColor': '#eee2a9',
      'joyTextColor': '#66564b',
      'pattern': style['pattern'] ?? 'lined',
      if (style['hideBorders'] == true) 'hideBorders': true,
      'paperColor': style['paperColor'] ?? '#fffdf7',
      'font': style['font'] ?? 'hand',
      'fontSize': style['fontSize'] ?? 18,
      'textColor': style['textColor'] ?? '#66564b',
    });
  }

  /// The first page of an empty journal (web: resetEditablePage).
  factory JournalPage.first() {
    final page = JournalPage.blank(1);
    page.data
      ..['pageName'] = 'Today'
      ..['title'] = 'Today, I want to remember…'
      ..['joys'] = [
        {'id': 1, 'text': 'slow mornings', 'done': false},
        {'id': 2, 'text': 'good music', 'done': false},
        {'id': 3, 'text': 'something sweet', 'done': false},
      ];
    return page;
  }

  String pageName(int index) => _string('pageName', 'Page ${index + 1}');
  String get pageDate => _string('pageDate', '');
  String get title => _string('title', 'Today, I want to remember…');
  String get note => _string('note', '');
  String get template => _string('template', 'free');
  String get templateTitle => _string('templateTitle', defaultTemplateTitles[template] ?? '');
  String get pattern => _string('pattern', 'lined');
  bool get hideBorders => data['hideBorders'] == true;
  String get paperColor => _string('paperColor', '#fffdf7');
  String get textColor => _string('textColor', '#66564b');
  String get font => _string('font', 'hand');
  double get fontSize => _num(data['fontSize'], 18);
  bool get joysVisible => data['joysVisible'] != false;
  String get joyTitle => _string('joyTitle', 'little joys');
  String get joyColor => _string('joyColor', '#eee2a9');
  String get joyTextColor => _string('joyTextColor', '#66564b');
  ({double x, double y}) get joyPosition {
    final p = data['joyPosition'];
    return p is Map ? (x: _num(p['x'], 53), y: _num(p['y'], 61)) : (x: 53.0, y: 61.0);
  }

  String? get drawingData {
    final value = data['drawingData'];
    return value is String && value.startsWith('data:image/') ? value : null;
  }

  List<Map<String, dynamic>> get photos => _list('photos');
  List<Map<String, dynamic>> get stickers => _list('placed');
  List<Map<String, dynamic>> get freeTexts => _list('freeTexts');
  List<Map<String, dynamic>> get joys => _list('joys');
  List<Map<String, dynamic>> get todoItems => _list('todoItems');

  /// Photos still waiting for upload carry `pendingUpload` (a token for the
  /// encrypted local copy) instead of `assetId`.
  bool get hasPendingPhotos => photos.any((p) => p['assetId'] is! String);

  JournalPage copyWith(void Function(Map<String, dynamic> data) edit) {
    final next = JournalPage(id: id, data: data);
    edit(next.data);
    return next;
  }

  JournalPage withId(String newId) => JournalPage(id: newId, data: data);

  bool get hasValidId => _uuidV4.hasMatch(id);

  /// The payload that is encrypted and saved. Device-only values are dropped;
  /// every other field, known or not, is kept as it was decrypted.
  Map<String, dynamic> toPayload() {
    final out = _deepCopy(data)..remove('id');
    final photos = out['photos'];
    if (photos is List) {
      out['photos'] = [
        for (final photo in photos)
          if (photo is Map)
            Map<String, dynamic>.from(photo)
              ..removeWhere((k, _) => _deviceOnlyPhotoFields.contains(k)),
      ];
    }
    final drawing = out['drawingData'];
    if (drawing is! String || drawing.isEmpty || !drawing.startsWith('data:')) out.remove('drawingData');
    return out;
  }

  /// Next free numeric id inside a list of objects (stickers, photos…).
  static int nextId(List<Map<String, dynamic>> items) =>
      items.fold<int>(0, (max, item) => (item['id'] is num && (item['id'] as num) > max) ? (item['id'] as num).toInt() : max) + 1;

  static int nextZ(JournalPage page) {
    var z = 0;
    for (final item in [...page.photos, ...page.stickers, ...page.freeTexts]) {
      final value = item['z'];
      if (value is num && value > z) z = value.toInt();
    }
    return z + 1;
  }

  String _string(String key, String fallback) {
    final value = data[key];
    return value is String && value.isNotEmpty ? value : fallback;
  }

  List<Map<String, dynamic>> _list(String key) {
    final value = data[key];
    if (value is! List) return const [];
    return [for (final item in value) if (item is Map) Map<String, dynamic>.from(item)];
  }
}

double _num(Object? value, double fallback) => value is num ? value.toDouble() : fallback;
double numOr(Object? value, double fallback) => _num(value, fallback);

/// An angle turned into -180…180 degrees with one decimal (what the page stores).
double normalizeDegrees(num degrees) {
  var d = degrees.toDouble() % 360;
  if (d > 180) d -= 360;
  if (d <= -180) d += 360;
  return double.parse(d.toStringAsFixed(1));
}

Map<String, dynamic> _deepCopy(Map<String, dynamic> value) => Map<String, dynamic>.from(_copy(value) as Map);

Object? _copy(Object? value) {
  if (value is Map) return {for (final e in value.entries) e.key.toString(): _copy(e.value)};
  if (value is List) return [for (final item in value) _copy(item)];
  return value;
}

/// Journal metadata (web `Book` without id).
class Book {
  const Book({required this.id, required this.title, required this.tone, required this.label, this.cover, this.extra = const {}});

  final String id;
  final String title;
  final String tone;
  final String label;
  final String? cover;

  /// The label to show: the old default "new memories" is just noise, so it is hidden.
  String get shownLabel => label.trim().toLowerCase() == 'new memories' ? '' : label;

  /// Metadata fields unknown to this app, kept on rename.
  final Map<String, dynamic> extra;

  /// Marker in the encrypted metadata of the one standalone vision board
  /// (`kind: board`). Web has no such field and lists it as a plain journal.
  static const boardKind = 'board';

  bool get isBoard => extra['kind'] == boardKind;

  /// Ice-blue cover every new journal starts with (same on the web).
  static const defaultCover = 'journal-11';

  static const covers = [
    'journal-1', 'journal-2', 'journal-3', 'journal-4', 'journal-5', 'journal-6', 'journal-7',
    'journal-8', 'journal-9', 'journal-10', 'journal-11', 'journal-12', 'journal-13',
  ];

  factory Book.fromMetadata(String id, Map<String, dynamic> m) {
    final cover = m['cover'];
    return Book(
      id: id,
      title: m['title'] is String ? m['title'] as String : 'Untitled journal',
      tone: m['tone'] is String ? m['tone'] as String : 'rose',
      label: m['label'] is String ? m['label'] as String : '',
      cover: cover is String && covers.contains(cover) ? cover : null,
      extra: Map<String, dynamic>.from(m)..removeWhere((k, _) => const {'title', 'tone', 'label', 'cover'}.contains(k)),
    );
  }

  Map<String, dynamic> toMetadata() => {
        ...extra,
        'title': title,
        'tone': tone,
        'label': label,
        if (cover != null) 'cover': cover,
      };

  Book copyWith({String? title, String? label, String? cover}) =>
      Book(id: id, title: title ?? this.title, tone: tone, label: label ?? this.label, cover: cover ?? this.cover, extra: extra);
}
