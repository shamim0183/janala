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

  /// files bigger than this are read / written in a background isolate (#120 "Next feels slow"): one server's
  /// list can be 70 000 titles, and turning that into JSON on the main thread froze the screen while Next scanned
  static const bigBytes = 256 * 1024, bigRows = 2000;

  /// read + decode + [parse] in one go; big files off the main thread, so loading never freezes the screen
  static Future<T?> readParsed<T>(String name, T Function(dynamic json) parse) async {
    try {
      final f = _f(name);
      if (!await f.exists()) return null;
      if (await f.length() < bigBytes) return parse(jsonDecode(await f.readAsString()));
      final path = f.path;
      return await Isolate.run(() => parse(jsonDecode(File(path).readAsStringSync())));
    } catch (_) {
      return null;
    }
  }

  /// write to a temporary file first, then rename: a phone switched off mid-write never loses data
  static Future<void> write(String name, Object? data) async {
    try {
      final f = _f(name);
      final tmp = File('${f.path}.tmp');
      // a big list (a server's titles) becomes JSON in a background isolate, so scanning never freezes the screen
      final text = data is List && data.length > bigRows ? await Isolate.run(() => jsonEncode(data)) : jsonEncode(data);
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  static Future<void> remove(String name) async {
    try {
      await _f(name).delete();
    } catch (_) {}
  }
}
