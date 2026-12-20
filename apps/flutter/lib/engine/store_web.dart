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

  /// same as the app version; the browser preview has no background isolates
  static Future<T?> readParsed<T>(String name, T Function(dynamic json) parse) async {
    final j = await read(name);
    if (j == null) return null;
    try {
      return parse(j);
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String name, Object? data) async {
    try {
      await _p.setString('store:$name', jsonEncode(data));
    } catch (_) {}
  }

  static Future<void> remove(String name) async => _p.remove('store:$name');
}
