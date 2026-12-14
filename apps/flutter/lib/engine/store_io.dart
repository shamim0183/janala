import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

/// JSON files in the app's private folder (cleared when the app is uninstalled).
/// All JSON encode/decode & file I/O runs on a background Dart Isolate so the UI thread never stutters.
class Store {
  static Directory? _dir;
  static final Map<String, Future<void>> _writeChains = {};

  static Future<void> init() async {
    final base = await getApplicationSupportDirectory();
    _dir = Directory('${base.path}/janala');
    await _dir!.create(recursive: true);
  }

  static File _f(String name) => File('${_dir!.path}/${name.replaceAll(RegExp(r'[^\w.-]'), '_')}.json');

  static Future<dynamic> read(String name) async {
    try {
      final path = _f(name).path;
      return await Isolate.run(() {
        final f = File(path);
        if (!f.existsSync()) return null;
        return jsonDecode(f.readAsStringSync());
      });
    } catch (_) {
      return null;
    }
  }

  /// Write to a temporary file first, then rename: a phone switched off mid-write never loses data.
  /// Serialized per file name and executed off the main UI isolate.
  static Future<void> write(String name, Object? data) {
    final path = _f(name).path;
    final prev = _writeChains[path] ?? Future<void>.value();
    final next = prev.catchError((_) {}).then((_) async {
      try {
        await Isolate.run(() {
          final tmp = File('$path.tmp');
          tmp.writeAsStringSync(jsonEncode(data));
          tmp.renameSync(path);
        });
      } catch (_) {}
    });
    _writeChains[path] = next;
    return next;
  }

  static Future<void> remove(String name) async {
    try {
      await _f(name).delete();
    } catch (_) {}
  }
}
