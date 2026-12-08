import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Anonymous usage, counted on this device: how often the app is opened, minutes it is on screen
/// and in which hours (Bangladesh time). Nothing about what is watched. Finished days ride along
/// with the once-a-day hello (hello.dart), so there are no extra requests. Same format as Normal
/// Janala (apps/web/src/lib/usage.ts), so Insights shows Next devices in the same table.
class Usage {
  static const _key = 'usage-days';

  /// Bangladesh time (UTC+6), the same clock the directory uses for its days
  static DateTime bdNow([DateTime? now]) => (now ?? DateTime.now()).toUtc().add(const Duration(hours: 6));
  static String bdDay([DateTime? now]) => bdNow(now).toIso8601String().substring(0, 10);

  // ── pure helpers (tested in test/usage_test.dart) ─────────────────────────────────────────

  static Map<String, dynamic> _day(Map<String, dynamic> m, DateTime now) {
    final k = bdDay(now);
    final d = m.putIfAbsent(k, () => <String, dynamic>{'day': k, 'opens': 0, 'minutes': 0, 'hours': List<int>.filled(24, 0)}) as Map<String, dynamic>;
    // older saves or bad data: make sure the shape is right
    final h = d['hours'];
    if (h is! List || h.length != 24) d['hours'] = List<int>.filled(24, 0);
    return d;
  }

  static void addOpen(Map<String, dynamic> m, DateTime now) {
    final d = _day(m, now);
    d['opens'] = ((d['opens'] as num?) ?? 0).toInt() + 1;
  }

  static void addMinutes(Map<String, dynamic> m, DateTime now, int n) {
    if (n <= 0) return;
    final d = _day(m, now);
    final hour = bdNow(now).hour;
    d['minutes'] = ((d['minutes'] as num?) ?? 0).toInt() + n;
    final hours = (d['hours'] as List).map((e) => (e as num).toInt()).toList();
    hours[hour] += n;
    d['hours'] = hours;
  }

  /// finished days not reported yet (today stays until tomorrow), oldest first, at most 7
  static List<Map<String, dynamic>> pendingOf(Map<String, dynamic> m, DateTime now) {
    final today = bdDay(now);
    final days = m.keys.where((k) => k.compareTo(today) < 0).toList()..sort();
    return days.skip(days.length > 7 ? days.length - 7 : 0).map((k) => Map<String, dynamic>.from(m[k] as Map)).toList();
  }

  /// drops the reported days; never keeps more than two weeks if reports keep failing
  static Map<String, dynamic> clearOf(Map<String, dynamic> m, Iterable<String> sent) {
    final left = Map<String, dynamic>.from(m)..removeWhere((k, _) => sent.contains(k));
    final keys = left.keys.toList()..sort();
    final keep = keys.skip(keys.length > 14 ? keys.length - 14 : 0).toSet();
    return {for (final k in keep) k: left[k]};
  }

  // ── storage ───────────────────────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_key);
      if (s == null) return {};
      final v = jsonDecode(s);
      return v is Map<String, dynamic> ? v : {};
    } catch (_) {
      return {};
    }
  }

  static Future<void> _save(Map<String, dynamic> m) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(m));
    } catch (_) {}
  }

  // one change at a time, so the clock and hello never overwrite each other
  static Future<void> _lock = Future.value();
  static Future<T> _edit<T>(Future<T> Function() f) {
    final r = _lock.then((_) => f());
    _lock = r.then((_) {}, onError: (_) {});
    return r;
  }

  static Future<List<Map<String, dynamic>>> pending() => _edit(() async => pendingOf(await _load(), DateTime.now()));

  static Future<void> clear(Iterable<String> days) => _edit(() async => _save(clearOf(await _load(), days)));

  // ── the clock ─────────────────────────────────────────────────────────────────────────────

  static Timer? _clock;
  static DateTime? _hiddenAt;

  /// counts the app as opened, then adds one minute for every minute it is on screen
  static void start() {
    if (_clock != null) return;
    _edit(() async {
      final m = await _load();
      addOpen(m, DateTime.now());
      await _save(m);
    });
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      final s = WidgetsBinding.instance.lifecycleState;
      // resumed = in front; inactive = visible but not focused (a PC window beside another one)
      if (s == AppLifecycleState.resumed || s == AppLifecycleState.inactive) {
        _edit(() async {
          final m = await _load();
          addMinutes(m, DateTime.now(), 1);
          await _save(m);
        });
      }
    });
    // a phone app coming back after more than 30 minutes in the background counts as another open
    // the binding keeps the listener alive for as long as the app runs
    AppLifecycleListener(
      onHide: () => _hiddenAt = DateTime.now(),
      onShow: () {
        final h = _hiddenAt;
        _hiddenAt = null;
        if (h != null && DateTime.now().difference(h) > const Duration(minutes: 30)) {
          _edit(() async {
            final m = await _load();
            addOpen(m, DateTime.now());
            await _save(m);
          });
        }
      },
    );
  }
}
