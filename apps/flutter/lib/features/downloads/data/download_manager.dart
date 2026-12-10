import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../core/types.dart';
import '../../../engine/engine.dart';
import '../domain/entities/download_item.dart';

/// Direct device-to-ISP-server offline download manager (0% Cloudflare server load).
/// Supports HTTP Range resume, live speed calculation, subtitle bundling, and clean cancellation.
class DownloadManager {
  DownloadManager._();

  static const _prefsKey = 'downloads:v1';
  static final _activeClients = <String, HttpClient>{};
  static final _cancelled = <String>{};
  static final _paused = <String>{};

  static List<DownloadItem> loadSaved() {
    try {
      final raw = Engine.prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return const [];
      return DownloadItem.decodeList(raw);
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveAll(List<DownloadItem> items) async {
    try {
      await Engine.prefs.setString(_prefsKey, DownloadItem.encodeList(items));
    } catch (_) {}
  }

  static String idFor(String url) => url.hashCode.toUnsigned(32).toRadixString(36);

  static Future<Directory> _downloadsDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}janala_downloads');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _extFromUrl(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    for (final ext in const ['.mkv', '.mp4', '.webm', '.avi', '.mov', '.m4v']) {
      if (path.endsWith(ext)) return ext;
    }
    return '.mp4';
  }

  static Future<String> allocatePath(String id, String url) async {
    final dir = await _downloadsDir();
    return '${dir.path}${Platform.pathSeparator}$id${_extFromUrl(url)}';
  }

  /// Downloads companion .srt/.vtt subtitle files next to the offline video.
  static Future<List<DownloadSubtitle>> downloadSubtitles(String id, List<Sub> subs) async {
    if (kIsWeb || subs.isEmpty) return const [];
    final dir = await _downloadsDir();
    final out = <DownloadSubtitle>[];
    var idx = 0;
    for (final s in subs.take(4)) {
      try {
        final uri = Uri.tryParse(s.url);
        if (uri == null) continue;
        final res = await http.get(uri).timeout(const Duration(seconds: 12));
        if (res.statusCode >= 200 && res.statusCode < 300 && res.bodyBytes.isNotEmpty) {
          final ext = s.url.toLowerCase().contains('.vtt') ? '.vtt' : '.srt';
          final f = File('${dir.path}${Platform.pathSeparator}${id}_sub_$idx$ext');
          await f.writeAsBytes(res.bodyBytes, flush: true);
          out.add(DownloadSubtitle(label: s.label, path: f.path));
          idx++;
        }
      } catch (_) {}
    }
    return out;
  }

  /// Streams [item] directly from the BDIX server into [item.filePath] with HTTP Range resume support.
  static Future<void> run(
    DownloadItem item, {
    required void Function(DownloadItem updated) onUpdate,
  }) async {
    if (kIsWeb) return;
    _cancelled.remove(item.id);
    _paused.remove(item.id);

    final file = File(item.filePath);
    var existing = 0;
    if (await file.exists()) {
      existing = await file.length();
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    _activeClients[item.id] = client;

    IOSink? sink;
    try {
      final uri = Uri.parse(item.url);
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'Janala/Next');
      if (existing > 0) {
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$existing-');
      }
      final res = await req.close();

      if (res.statusCode != 200 && res.statusCode != 206) {
        onUpdate(item.copyWith(
          status: DownloadStatus.failed,
          speedBps: 0,
          error: 'HTTP ${res.statusCode}',
        ));
        return;
      }

      final resuming = res.statusCode == 206 && existing > 0;
      if (!resuming) existing = 0;
      final contentLen = res.contentLength;
      final total = contentLen > 0 ? (existing + contentLen) : item.totalBytes;

      sink = file.openWrite(mode: resuming ? FileMode.append : FileMode.write);
      var received = existing;
      var lastBytes = received;
      var lastTick = DateTime.now();

      onUpdate(item.copyWith(
        status: DownloadStatus.downloading,
        receivedBytes: received,
        totalBytes: total,
        clearError: true,
      ));

      await for (final chunk in res) {
        if (_cancelled.contains(item.id) || _paused.contains(item.id)) {
          break;
        }
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        final diffMs = now.difference(lastTick).inMilliseconds;
        if (diffMs >= 350) {
          final speed = ((received - lastBytes) * 1000 / diffMs).round();
          lastBytes = received;
          lastTick = now;
          onUpdate(item.copyWith(
            status: DownloadStatus.downloading,
            receivedBytes: received,
            totalBytes: total > 0 ? total : received,
            speedBps: speed,
          ));
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (_cancelled.contains(item.id)) {
        await deleteFiles(item);
        return;
      }
      if (_paused.contains(item.id)) {
        onUpdate(item.copyWith(
          status: DownloadStatus.paused,
          receivedBytes: received,
          totalBytes: total,
          speedBps: 0,
        ));
        return;
      }

      onUpdate(item.copyWith(
        status: DownloadStatus.completed,
        receivedBytes: received,
        totalBytes: received,
        speedBps: 0,
        clearError: true,
      ));
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      if (_cancelled.contains(item.id)) {
        await deleteFiles(item);
      } else if (_paused.contains(item.id)) {
        onUpdate(item.copyWith(status: DownloadStatus.paused, speedBps: 0));
      } else {
        onUpdate(item.copyWith(
          status: DownloadStatus.failed,
          speedBps: 0,
          error: '$e',
        ));
      }
    } finally {
      _activeClients.remove(item.id)?.close(force: true);
    }
  }

  static void pause(String id) {
    _paused.add(id);
    _activeClients.remove(id)?.close(force: true);
  }

  static void cancel(String id) {
    _cancelled.add(id);
    _activeClients.remove(id)?.close(force: true);
  }

  static Future<void> deleteFiles(DownloadItem item) async {
    try {
      final f = File(item.filePath);
      if (await f.exists()) await f.delete();
    } catch (_) {}
    for (final s in item.subs) {
      try {
        final sf = File(s.path);
        if (await sf.exists()) await sf.delete();
      } catch (_) {}
    }
  }
}
