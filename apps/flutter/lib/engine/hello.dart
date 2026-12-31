import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/app.dart';
import '../ui/whats_new.dart' show kVersion;
import 'engine.dart';

/// Once a day: tells the directory "one Janala Next device was used today" with a random id and the
/// phone's model (for the owner's device list). Nothing about what is watched; no name or IP kept.
class Hello {
  static const _ch = MethodChannel('net.janala.next/update');

  /// May the device model go along today? On unless switched off in Settings (null = no choice made). Without a
  /// choice it starts the day after this version first ran, so "What's new" and the switch come before anything is
  /// sent. Same rule as Normal Janala (usage.ts statsOn).
  static bool statsOn(bool? choice, String? from, String today) => choice ?? (from != null && today.compareTo(from) > 0);

  /// "Samsung SM-A515F (Android 13)", "Windows PC (10.0.22631)"; '' when it isn't known
  static Future<String> deviceModel() async {
    try {
      if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
        final v = RegExp(r'(\d+\.\d+\.\d+)').firstMatch(Platform.operatingSystemVersion)?.group(1);
        return '${Platform.isWindows ? 'Windows' : Platform.isMacOS ? 'Mac' : 'Linux'} PC${v != null ? ' ($v)' : ''}';
      }
      return await _ch.invokeMethod<String>('model') ?? '';
    } catch (_) {
      return '';
    }
  }

  static DateTime? _tried;

  /// Safe to call often: it asks at most once an hour until it worked (offline at the start, or left open for days).
  static Future<void> send() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final day = DateTime.now().toUtc().add(const Duration(hours: 6)).toIso8601String().substring(0, 10);
      // noted at the very first run, also when today's hello has gone already: otherwise sending starts a day late
      final from = prefs.getString('stats-from');
      if (from == null) await prefs.setString('stats-from', day);
      if (prefs.getString('hello-day') == day) return;
      final tried = _tried;
      if (tried != null && DateTime.now().difference(tried).abs() < const Duration(hours: 1)) return;
      _tried = DateTime.now();
      var dev = prefs.getString('dev-id');
      if (dev == null) {
        final r = Random.secure();
        dev = List.generate(12, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        await prefs.setString('dev-id', dev);
      }
      var model = '';
      // the device model unless switched off in Settings; the random daily count always
      final choice = prefs.getBool('share-stats'); // off: 1 / 0 only goes into the day's totals of devices with it off / on
      final share = statsOn(choice, from, day);
      if (share) model = await deviceModel();
      final res = await http
          .post(dirUri('/v1/hello'),
              headers: {'Content-Type': 'application/json'}, body: jsonEncode({'dev': dev, 'plat': 'next', 'model': model, 'off': choice == false ? 1 : 0}))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        await prefs.setString('hello-day', day);
        // the server takes problem reports (problems.dart)
        await prefs.setBool('problems-ok', res.body.contains('"problems":true'));
      }
    } catch (_) {
      // offline or the directory is down: try again next time the app opens
    }
  }

  // ── Live online presence (3-minute foreground heartbeat, 5-minute RAM TTL on server) ──
  static const _pingEvery = Duration(minutes: 3);
  static const _pingMinGap = Duration(seconds: 20);
  static bool _presenceStarted = false;
  static bool _foreground = true;
  static bool _pingSentEver = false;
  static DateTime? _lastPingAt;
  static String _lastAct = '';
  static String? _cachedModel;
  static Timer? _pingTimer;

  static String _currentAct() {
    final tab = AppState.tab.value;
    if (tab == 3) return 'live';
    if (Engine.playing) return 'play';
    return switch (tab) {
      0 => 'home',
      1 => 'movies',
      2 => 'series',
      4 => 'search',
      5 => 'settings',
      _ => 'other',
    };
  }

  /// Start foreground heartbeat for the owner's live online counter (off when statistics are off).
  static void startPresence() {
    if (_presenceStarted) return;
    _presenceStarted = true;
    AppState.tab.addListener(() => pingNow());
    Future<void>.delayed(const Duration(seconds: 10), () => pingNow(force: true));
    _pingTimer = Timer.periodic(const Duration(minutes: 1), (_) => pingNow());
  }

  static void onLifecycle(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      Future<void>.delayed(const Duration(seconds: 2), () => pingNow());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      _foreground = false;
      bye();
    }
  }

  static Future<void> pingNow({bool force = false}) async {
    if (!_presenceStarted || !_foreground) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final day = DateTime.now().toUtc().add(const Duration(hours: 6)).toIso8601String().substring(0, 10);
      final from = prefs.getString('stats-from') ?? day;
      if (!statsOn(prefs.getBool('share-stats'), from, day)) return;
      var dev = prefs.getString('dev-id');
      if (dev == null) {
        final r = Random.secure();
        dev = List.generate(12, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        await prefs.setString('dev-id', dev);
      }
      final act = _currentAct();
      final now = DateTime.now();
      final last = _lastPingAt;
      if (!force && last != null) {
        final gap = act == _lastAct ? _pingEvery : _pingMinGap;
        if (now.difference(last).abs() < gap) return;
      }
      _lastPingAt = now;
      _lastAct = act;
      _pingSentEver = true;
      _cachedModel ??= await deviceModel();
      await http
          .post(
            dirUri('/v1/ping'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'dev': dev, 'plat': 'next', 'model': _cachedModel ?? '', 'ver': kVersion, 'act': act}),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      // best-effort: never block playback or UI
    }
  }

  static Future<void> bye() async {
    if (!_pingSentEver) return;
    _pingSentEver = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final dev = prefs.getString('dev-id');
      if (dev == null || dev.isEmpty) return;
      await http
          .post(
            dirUri('/v1/bye'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'dev': dev}),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  static void stopPresence() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _presenceStarted = false;
  }
}
