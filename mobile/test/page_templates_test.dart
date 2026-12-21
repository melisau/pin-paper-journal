// Template editing rules: same fields and limits as the web, unknown fields
// untouched, and the pages written here are checked by the web's own code
// (tests/mobile-template-fixture.test.ts).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pin_paper/data/journal_page.dart';
import 'package:pin_paper/data/page_templates.dart';

void main() {
  test('habit ticks extend the list and toggle', () {
    final d = <String, dynamic>{};
    toggleHabit(d, 3);
    expect(d['trackerChecks'], [false, false, false, true]);
    expect(habitChecked(d, 3), isTrue);
    toggleHabit(d, 3);
    expect(habitChecked(d, 3), isFalse);
    expect(habitChecked(d, 30), isFalse);
  });

  test('mood entries use hex colours and null holes like a sparse JS array', () {
    final d = <String, dynamic>{};
    setMood(d, 2, moodMarkers[0]);
    expect(d['moodEntries'], [null, null, {'marker': '😊', 'color': '#f1c979'}]);
    expect(moodEntry(d, 2)!.marker, '😊');
    expect(moodEntry(d, 0), isNull);
    clearMood(d, 2);
    expect(moodEntry(d, 2), isNull);
    // A colour-only marker has an empty string, as on the web.
    setMood(d, 0, moodMarkers[4]);
    expect((d['moodEntries'] as List).first, {'marker': '', 'color': '#e6a4a1'});
  });

  test('weekly notes are cut at 120 characters', () {
    final d = <String, dynamic>{};
    setWeeklyNote(d, 6, 'x' * 200);
    expect((d['weeklyNotes'] as List).length, 7);
    expect(weeklyNote(d, 6).length, 120);
    expect(weeklyNote(d, 0), '');
  });

  test('vision goals: limits, unknown categories and unique ids', () {
    final d = <String, dynamic>{
      'visionGoals': [
        {'id': 1, 'category': 'martian', 'text': 'y' * 100, 'done': 'yes'},
        'junk',
        {'id': 'bad'},
      ],
    };
    final goals = visionGoals(d);
    expect(goals, [
      {'id': 1, 'category': 'growth', 'text': 'y' * 80, 'done': false},
    ]);
    expect(visionGoalSpot(goals.single, 0), visionAutoSpot(0));
    final id = addVisionGoal(d, 'travel');
    expect(id, isNotNull);
    updateVisionGoal(d, id!, text: 'See the sea', done: true, color: '#ffffff');
    final added = visionGoals(d).last;
    expect(added['text'], 'See the sea');
    expect(added['done'], true);
    expect(added['color'], '#ffffff');
    expect(added['x'], isA<num>(), reason: 'a new goal gets a spot on the page');
    updateVisionGoal(d, id, x: 30.5, y: 40, width: 60);
    expect(visionGoalSpot(visionGoals(d).last, 1), (x: 30.5, y: 40.0));
    expect(visionGoalWidth(visionGoals(d).last), 60);
    final first = visionGoalSpot(visionGoals(d).first, 0);
    removeVisionGoal(d, id);
    expect(visionGoals(d).length, 1);
    expect(visionGoalSpot(visionGoals(d).first, 0), first);
    for (var i = 0; i < 60; i++) {
      addVisionGoal(d, 'fun');
    }
    expect(visionGoals(d).length, maxVisionGoals);
    expect(addVisionGoal(d, 'fun'), isNull);
  });

  test('changing to vision matches the web and back restores the layout', () {
    final d = <String, dynamic>{'template': 'habit', 'pattern': 'lined', 'paperColor': '#ffffff', 'joysVisible': true, 'weird': 1};
    applyTemplate(d, 'vision');
    expect(d['template'], 'vision');
    expect(d['templateTitle'], 'Vision board');
    expect(d['templateLayout'], visionTemplateLayout);
    expect(d['joysVisible'], isFalse);
    expect(d['pattern'], 'cork');
    expect(d['paperColor'], '#c99f73');
    expect(d['weird'], 1, reason: 'unknown fields stay');
    applyTemplate(d, 'weekly');
    expect(d['templateLayout'], defaultTemplateLayout);
    expect(d['templateTitle'], 'Weekly plan');
    expect(d['pattern'], 'cork', reason: 'paper stays as the person has it');
  });

  test('template pages written here pass the web checks', () {
    final pages = <Map<String, dynamic>>[];
    for (final id in ['habit', 'mood', 'weekly', 'vision']) {
      final d = JournalPage(id: 'x', data: {'visionBoard': 'web-only', 'pageDate': '2026-12-05'}).data;
      applyTemplate(d, id);
      switch (id) {
        case 'habit':
          toggleHabit(d, 0);
          toggleHabit(d, 34);
        case 'mood':
          setMood(d, 4, moodMarkers[1]);
          setMood(d, 30, moodMarkers[4]);
        case 'weekly':
          setWeeklyNote(d, 0, 'Dentist 10:00');
          setWeeklyNote(d, 6, 'Rest');
        case 'vision':
          addVisionGoal(d, 'health', id: 1001);
          addVisionGoal(d, 'money', id: 1002);
          updateVisionGoal(d, visionGoals(d).first['id'] as num, text: 'Run 5 km', done: true);
      }
      pages.add(JournalPage(id: 'x', data: d).toPayload());
    }
    Directory('test/fixtures').createSync(recursive: true);
    // Committed on purpose: tests/mobile-template-fixture.test.ts (web side) reads it.
    File('test/fixtures/dart_templates.json').writeAsStringSync('${jsonEncode(pages)}\n');
  });
}
