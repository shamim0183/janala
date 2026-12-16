import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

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

  /// Read + decode + [parse] many files in ONE background isolate (cheap phones never freeze on launch
  /// while a large saved catalog is loaded). Missing / broken files are left out of the result.
  static Future<Map<String, Object?>> readMany(List<String> names, Object? Function(String name, dynamic json) parse) async {
    if (_dir == null || names.isEmpty) return {};
    final files = {for (final n in names) n: _f(n).path};
    try {
      return await _inIsolate(files, parse);
    } catch (_) {
      return _readManySync(files, parse);
    }
  }

  // a plain (non-async) function: the closure sent to the isolate captures only these two values
  static Future<Map<String, Object?>> _inIsolate(Map<String, String> files, Object? Function(String name, dynamic json) parse) =>
      Isolate.run(() => _readManySync(files, parse));

  static Map<String, Object?> _readManySync(Map<String, String> files, Object? Function(String name, dynamic json) parse) {
    final out = <String, Object?>{};
    for (final e in files.entries) {
      try {
        final f = File(e.value);
        if (!f.existsSync()) continue;
        final v = parse(e.key, jsonDecode(f.readAsStringSync()));
        if (v != null) out[e.key] = v;
      } catch (_) {}
    }
    return out;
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
