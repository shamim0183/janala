import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Web preview only: the browser's storage.
class Store {
  static late SharedPreferences _p;
  static Future<void> init() async => _p = await SharedPreferences.getInstance();
  static Future<dynamic> read(String name) async {
    final s = _p.getString('store:$name');
    if (s == null) return null;
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, Object?>> readMany(List<String> names, Object? Function(String name, dynamic json) parse) async {
    final out = <String, Object?>{};
    for (final n in names) {
      try {
        final j = await read(n);
        if (j == null) continue;
        final v = parse(n, j);
        if (v != null) out[n] = v;
      } catch (_) {}
    }
    return out;
  }

  static Future<void> write(String name, Object? data) async {
    try {
      await _p.setString('store:$name', jsonEncode(data));
    } catch (_) {}
  }

  static Future<void> remove(String name) async => _p.remove('store:$name');
}
