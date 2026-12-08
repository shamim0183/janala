import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/usage.dart';

void main() {
  // 8 Dec 2026, 20:30 in Bangladesh = 14:30 UTC
  final evening = DateTime.utc(2026, 12, 8, 14, 30);
  // 9 Dec 2026, 00:10 in Bangladesh = 8 Dec 18:10 UTC (a new day in Bangladesh, not yet in UTC)
  final afterMidnight = DateTime.utc(2026, 12, 8, 18, 10);

  test('days and hours follow Bangladesh time', () {
    expect(Usage.bdDay(evening), '2026-12-08');
    expect(Usage.bdDay(afterMidnight), '2026-12-09');
  });

  test('opens and minutes add up per day and per hour', () {
    final m = <String, dynamic>{};
    Usage.addOpen(m, evening);
    for (var i = 0; i < 45; i++) {
      Usage.addMinutes(m, evening, 1);
    }
    Usage.addMinutes(m, afterMidnight, 5);
    final d8 = m['2026-12-08'] as Map<String, dynamic>;
    expect(d8['opens'], 1);
    expect(d8['minutes'], 45);
    expect((d8['hours'] as List)[20], 45);
    expect((d8['hours'] as List).length, 24);
    final d9 = m['2026-12-09'] as Map<String, dynamic>;
    expect(d9['minutes'], 5);
    expect((d9['hours'] as List)[0], 5);
    expect(d9['opens'], 0);
  });

  test('only finished days are sent, oldest first, at most 7', () {
    final m = <String, dynamic>{};
    for (var i = 1; i <= 10; i++) {
      Usage.addMinutes(m, DateTime.utc(2026, 12, i, 6), i);
    }
    final now = DateTime.utc(2026, 12, 10, 6); // 10 Dec in Bangladesh: today, not sent
    final p = Usage.pendingOf(m, now);
    expect(p.map((d) => d['day']), ['2026-12-03', '2026-12-04', '2026-12-05', '2026-12-06', '2026-12-07', '2026-12-08', '2026-12-09']);
    // the shape the directory expects, after a JSON round trip (as saved on the device)
    final back = jsonDecode(jsonEncode(p.last)) as Map<String, dynamic>;
    expect(back['minutes'], 9);
    expect((back['hours'] as List).length, 24);
  });

  test('sent days are removed, today stays, never more than 14 days kept', () {
    final m = <String, dynamic>{};
    for (var i = 1; i <= 20; i++) {
      Usage.addMinutes(m, DateTime.utc(2026, 11, i, 6), 1);
    }
    final left = Usage.clearOf(m, ['2026-11-19']);
    expect(left.containsKey('2026-11-19'), isFalse);
    expect(left.containsKey('2026-11-20'), isTrue);
    expect(left.length, 14);
    expect(left.keys.toList()..sort(), isNot(contains('2026-11-01')));
  });

  test('a saved day with a broken hours list is repaired', () {
    final m = <String, dynamic>{
      '2026-12-08': <String, dynamic>{'day': '2026-12-08', 'opens': 2, 'minutes': 3, 'hours': [1, 2]},
    };
    Usage.addMinutes(m, evening, 1);
    final d = m['2026-12-08'] as Map<String, dynamic>;
    expect(d['minutes'], 4);
    expect((d['hours'] as List).length, 24);
  });
}
