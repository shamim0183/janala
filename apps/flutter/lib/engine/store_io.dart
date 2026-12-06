import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// JSON files in the app's private folder (cleared when the app is uninstalled).
class Store {
  static Directory? _dir;

  static Future<void> init() async {
    final base = await getApplicationSupportDirectory();
    _dir = Directory('${base.path}/janala');
    await _dir!.create(recursive: true);
  }

  static File _f(String name) => File('${_dir!.path}/${name.replaceAll(RegExp(r'[^\w.-]'), '_')}.json');

  static Future<dynamic> read(String name) async {
    try {
      final f = _f(name);
      if (!await f.exists()) return null;
      return jsonDecode(await f.readAsString());
    } catch (_) {
      return null;
    }
  }

  /// write to a temporary file first, then rename: a phone switched off mid-write never loses data
  static Future<void> write(String name, Object? data) async {
    try {
      final f = _f(name);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(data), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  static Future<void> remove(String name) async {
    try {
      await _f(name).delete();
    } catch (_) {}
  }
}
