import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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
}
