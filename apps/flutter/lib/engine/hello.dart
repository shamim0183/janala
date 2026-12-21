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

  static Future<void> send() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final day = DateTime.now().toUtc().add(const Duration(hours: 6)).toIso8601String().substring(0, 10);
      if (prefs.getString('hello-day') == day) return;
      var dev = prefs.getString('dev-id');
      if (dev == null) {
        final r = Random.secure();
        dev = List.generate(12, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        await prefs.setString('dev-id', dev);
      }
      var model = '';
      // the device model only with the viewer's yes (StatsConsent); the random daily count always
      final share = prefs.getBool('share-stats') == true;
      if (share && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
        // "Windows PC (10.0.22631)"
        final v = RegExp(r'(\d+\.\d+\.\d+)').firstMatch(Platform.operatingSystemVersion)?.group(1);
        model = '${Platform.isWindows ? 'Windows' : Platform.isMacOS ? 'Mac' : 'Linux'} PC${v != null ? ' ($v)' : ''}';
      } else if (share) {
        try {
          model = await _ch.invokeMethod<String>('model') ?? '';
        } catch (_) {}
      }
      final res = await http
          .post(dirUri('/v1/hello'),
              headers: {'Content-Type': 'application/json'}, body: jsonEncode({'dev': dev, 'plat': 'next', 'model': model}))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) await prefs.setString('hello-day', day);
    } catch (_) {
      // offline or the directory is down: try again next time the app opens
    }
  }
}
