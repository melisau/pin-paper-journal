/// Template data rules shared with the web (lib/journal-model.ts,
/// lib/vision-board.ts, components/journal-app.tsx). Every function edits a
/// copy of the decrypted page map and touches only the fields it owns, so
/// fields this app does not know stay as they were.
library;

import 'dart:ui';

const templateIds = ['free', 'habit', 'mood', 'weekly', 'todo', 'vision'];

const habitCells = 35;
const moodDays = 31;
const weekDays = 7;
const maxWeeklyNoteLength = 120;
const maxVisionGoals = 40;
const maxVisionGoalLength = 80;

const defaultTemplateLayout = {'x': 12, 'y': 31, 'width': 79, 'height': 57};
const visionTemplateLayout = {'x': 6, 'y': 62, 'width': 88, 'height': 32};
/// Colours a goal note can take (besides its life area's own colour).
const visionGoalColors = ['#cfe3c8', '#d6e0ee', '#cfe7ea', '#f4d3d6', '#e6ecc4', '#f1e1c8', '#f3e6b3', '#e4d8ef', '#ffffff', '#f7b7a3', '#b8d8f0', '#d9c2a3'];
const corkPaper = {'pattern': 'cork', 'paperColor': '#c99f73', 'textColor': '#3f2c20'};

const moodMarkers = <({String marker, Color color})>[
  (marker: '😊', color: Color(0xFFF1C979)),
  (marker: '😌', color: Color(0xFF9FC7AD)),
  (marker: '😐', color: Color(0xFFAEB9C8)),
  (marker: '😔', color: Color(0xFFA99BC3)),
  (marker: '', color: Color(0xFFE6A4A1)),
];

/// Life areas of the vision board: id → English label, icon, card colour.
const visionCategories = <String, ({String label, String icon, Color color})>{
  'health': (label: 'Health', icon: '🌿', color: Color(0xFFCFE3C8)),
  'career': (label: 'Career', icon: '💼', color: Color(0xFFD6E0EE)),
  'travel': (label: 'Travel', icon: '✈️', color: Color(0xFFCFE7EA)),
  'love': (label: 'Love', icon: '💗', color: Color(0xFFF4D3D6)),
  'growth': (label: 'Growth', icon: '🌱', color: Color(0xFFE6ECC4)),
  'home': (label: 'Home', icon: '🏡', color: Color(0xFFF1E1C8)),
  'money': (label: 'Money', icon: '🪙', color: Color(0xFFF3E6B3)),
  'fun': (label: 'Fun', icon: '🎈', color: Color(0xFFE4D8EF)),
};

const defaultTitles = {
  'free': '',
  'habit': 'Habit tracker',
  'mood': 'Mood tracker',
  'weekly': 'Weekly plan',
  'todo': 'To-do list',
  'vision': 'Vision board',
};

/// Switches the page template like `changeTemplate` on the web.
void applyTemplate(Map<String, dynamic> data, String id) {
  final previous = data['template'] as String? ?? 'free';
  if (id == previous) return;
  data['template'] = id;
  data['templateTitle'] = defaultTitles[id] ?? '';
  if (id == 'vision' || previous == 'vision') {
    data['templateLayout'] = Map<String, dynamic>.from(id == 'vision' ? visionTemplateLayout : defaultTemplateLayout);
  }
  if (id == 'vision') data['joysVisible'] = false;
  if (id == 'vision' && data['pattern'] != corkPaper['pattern']) {
    data['pattern'] = corkPaper['pattern'];
    data['paperColor'] = corkPaper['paperColor'];
    data['textColor'] = corkPaper['textColor'];
  }
}

/// Habit tracker: tap a day to tick it. Missing entries count as unticked.
void toggleHabit(Map<String, dynamic> data, int index) {
  final list = [...((data['trackerChecks'] as List?) ?? const [])];
  while (list.length <= index) {
    list.add(false);
  }
  list[index] = list[index] != true;
  data['trackerChecks'] = list;
}

bool habitChecked(Map<String, dynamic> data, int index) {
  final list = data['trackerChecks'];
  return list is List && index < list.length && list[index] == true;
}

/// Mood tracker entry for [index], or null. JSON from the web can hold
/// `null` for days never set.
({String marker, Color color})? moodEntry(Map<String, dynamic> data, int index) {
  final list = data['moodEntries'];
  if (list is! List || index >= list.length) return null;
  final entry = list[index];
  if (entry is! Map) return null;
  final color = _parseColor(entry['color']);
  if (color == null) return null;
  return (marker: entry['marker'] as String? ?? '', color: color);
}

/// Sets a day, like the web, so a second tap with the same marker keeps it.
void setMood(Map<String, dynamic> data, int index, ({String marker, Color color}) entry) {
  final list = [...((data['moodEntries'] as List?) ?? const [])];
  while (list.length <= index) {
    list.add(null); // a sparse JS array serialises its holes as null
  }
  list[index] = {'marker': entry.marker, 'color': _hex(entry.color)};
  data['moodEntries'] = list;
}

void clearMood(Map<String, dynamic> data, int index) {
  final list = data['moodEntries'];
  if (list is! List || index >= list.length) return;
  final next = [...list];
  next[index] = null;
  data['moodEntries'] = next;
}

String weeklyNote(Map<String, dynamic> data, int index) {
  final list = data['weeklyNotes'];
  return list is List && index < list.length && list[index] is String ? list[index] as String : '';
}

void setWeeklyNote(Map<String, dynamic> data, int index, String note) {
  final list = [...((data['weeklyNotes'] as List?) ?? const [])];
  while (list.length <= index) {
    list.add('');
  }
  list[index] = note.length > maxWeeklyNoteLength ? note.substring(0, maxWeeklyNoteLength) : note;
  data['weeklyNotes'] = list;
}

List<Map<String, dynamic>> visionGoals(Map<String, dynamic> data) {
  final list = data['visionGoals'];
  if (list is! List) return const [];
  final goals = <Map<String, dynamic>>[];
  for (final item in list) {
    if (item is! Map || item['id'] is! num) continue;
    goals.add({
      'id': item['id'],
      'category': visionCategories.containsKey(item['category']) ? item['category'] : 'growth',
      'text': item['text'] is String ? _clip(item['text'] as String) : '',
      'done': item['done'] == true,
      if (item['x'] is num && item['y'] is num) ...{'x': item['x'], 'y': item['y']},
      if (_parseColor(item['color']) != null) 'color': item['color'],
      if (item['width'] is num) 'width': (item['width'] as num).clamp(20, 90),
    });
    if (goals.length == maxVisionGoals) break;
  }
  return goals;
}

/// Adds an empty goal and returns its id, or null when the board is full.
int? addVisionGoal(Map<String, dynamic> data, String category, {int? id}) {
  final goals = visionGoals(data);
  if (goals.length >= maxVisionGoals) return null;
  var unique = id ?? DateTime.now().millisecondsSinceEpoch;
  if (goals.any((g) => g['id'] == unique)) {
    unique = goals.map((g) => (g['id'] as num).toInt()).reduce((a, b) => a > b ? a : b) + 1;
  }
  final spot = visionAutoSpot(goals.length);
  data['visionGoals'] = [...goals, {'id': unique, 'category': category, 'text': '', 'done': false, 'x': spot.x, 'y': spot.y}];
  return unique;
}

/// Where the [index]th goal note sits until the user moves it: two columns
/// under the page title, then a second lap shifted a little to the right.
({double x, double y}) visionAutoSpot(int index) {
  final lap = index ~/ 16;
  final slot = index % 16;
  return (x: 6.0 + (slot % 2) * 48 + lap * 3, y: 20.0 + (slot ~/ 2) * 9.5 + lap * 3);
}

/// Position of a goal note in page percent: the stored one, or the auto spot.
({double x, double y}) visionGoalSpot(Map<String, dynamic> goal, int index) {
  final x = goal['x'], y = goal['y'];
  if (x is num && y is num) return (x: x.toDouble(), y: y.toDouble());
  return visionAutoSpot(index);
}

/// Width of a goal note in page percent (pinch to change).
double visionGoalWidth(Map<String, dynamic> goal) => goal['width'] is num ? (goal['width'] as num).clamp(20, 90).toDouble() : 42.0;

/// Background of a goal note: its own colour, else the life area's.
Color visionGoalColor(Map<String, dynamic> goal) =>
    _parseColor(goal['color']) ?? (visionCategories[goal['category']] ?? visionCategories['growth']!).color;

void updateVisionGoal(Map<String, dynamic> data, num id, {String? text, bool? done, String? color, double? x, double? y, double? width}) {
  data['visionGoals'] = [
    for (final (i, g) in visionGoals(data).indexed)
      if (g['id'] == id)
        {
          ...g,
          'text': ?(text == null ? null : _clip(text)),
          'done': ?done,
          'color': ?color,
          'width': ?width,
          // Moving one note pins it; its siblings keep the spots they show now.
          if (x != null && y != null) ...{'x': x, 'y': y} else ...{'x': visionGoalSpot(g, i).x, 'y': visionGoalSpot(g, i).y},
        }
      else
        g,
  ];
}

void removeVisionGoal(Map<String, dynamic> data, num id) {
  // Keep the others where they are even though their list index changes.
  data['visionGoals'] = [
    for (final (i, g) in visionGoals(data).indexed)
      if (g['id'] != id) {...g, 'x': visionGoalSpot(g, i).x, 'y': visionGoalSpot(g, i).y},
  ];
}

String _clip(String text) => text.length > maxVisionGoalLength ? text.substring(0, maxVisionGoalLength) : text;

Color? _parseColor(Object? value) {
  if (value is! String) return null;
  final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(value);
  return m == null ? null : Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
