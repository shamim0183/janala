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
  static const _customDirKey = 'downloads:customDir';
  static final _activeClients = <String, HttpClient>{};
  static final _cancelled = <String>{};
  static final _paused = <String>{};

  static bool get isDesktop => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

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

  static Future<String> getDefaultDirPath() async {
    final base = await getApplicationDocumentsDirectory();
    return '${base.path}${Platform.pathSeparator}janala_downloads';
  }

  static String? getCustomDirPath() {
    try {
      final v = Engine.prefs.getString(_customDirKey)?.trim();
      return (v != null && v.isNotEmpty) ? v : null;
    } catch (_) {
      return null;
    }
  }

  static Future<String> getDownloadDirPath() async {
    final custom = getCustomDirPath();
    if (custom != null) return custom;
    return getDefaultDirPath();
  }

  /// Sets a user-chosen download folder (any drive/folder), or resets to default if null/empty.
  /// Returns null on success or an error message if the directory is not writable.
  static Future<String?> setCustomDownloadDir(String? path) async {
    final trimmed = path?.trim() ?? '';
    if (trimmed.isEmpty) {
      await Engine.prefs.remove(_customDirKey);
      return null;
    }
    try {
      final dir = Directory(trimmed);
      if (!await dir.exists()) await dir.create(recursive: true);
      final probe = File('${dir.path}${Platform.pathSeparator}.janala_write_test');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      await Engine.prefs.setString(_customDirKey, dir.path);
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// Opens the native OS folder picker on Desktop (Windows/macOS/Linux).
  static Future<String?> pickFolderNative({String? initialDir}) async {
    if (!isDesktop) return null;
    try {
      if (Platform.isWindows) {
        final safeInit = (initialDir ?? '').replaceAll("'", "''");
        final script =
            "Add-Type -AssemblyName System.Windows.Forms; "
            "\$d = New-Object System.Windows.Forms.FolderBrowserDialog; "
            "\$d.Description = 'Select Janala Downloads Folder'; "
            "\$d.ShowNewFolderButton = \$true; "
            "${safeInit.isNotEmpty ? "\$d.SelectedPath = '$safeInit'; " : ''}"
            "if (\$d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { Write-Output \$d.SelectedPath }";
        final res = await Process.run('powershell', ['-NoProfile', '-STA', '-Command', script]);
        final out = (res.stdout as String).trim();
        return out.isNotEmpty ? out : null;
      }
      if (Platform.isMacOS) {
        final res = await Process.run('osascript', ['-e', 'POSIX path of (choose folder with prompt "Select Janala Downloads Folder")']);
        final out = (res.stdout as String).trim();
        return out.isNotEmpty ? out : null;
      }
      if (Platform.isLinux) {
        final res = await Process.run('zenity', ['--file-selection', '--directory', '--title=Select Janala Downloads Folder']);
        final out = (res.stdout as String).trim();
        return out.isNotEmpty ? out : null;
      }
    } catch (_) {}
    return null;
  }

  /// Opens the download folder (or highlights [filePath]) in the OS file manager on Desktop.
  static Future<void> openFolder({String? filePath}) async {
    if (!isDesktop) return;
    try {
      if (Platform.isWindows) {
        if (filePath != null && await File(filePath).exists()) {
          await Process.start('explorer.exe', ['/select,${filePath.replaceAll('/', '\\')}']);
        } else {
          final dir = await _downloadsDir();
          await Process.start('explorer.exe', [dir.path.replaceAll('/', '\\')]);
        }
      } else if (Platform.isMacOS) {
        if (filePath != null && await File(filePath).exists()) {
          await Process.start('open', ['-R', filePath]);
        } else {
          final dir = await _downloadsDir();
          await Process.start('open', [dir.path]);
        }
      } else if (Platform.isLinux) {
        final target = (filePath != null && await File(filePath).exists()) ? File(filePath).parent.path : (await _downloadsDir()).path;
        await Process.start('xdg-open', [target]);
      }
    } catch (_) {}
  }

  static Future<Directory> _downloadsDir() async {
    final path = await getDownloadDirPath();
    final dir = Directory(path);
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

  static String _safeName(String? title) {
    if (title == null || title.trim().isEmpty) return '';
    final cleaned = title
        .trim()
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '')
        .replaceAll(RegExp(r'\s+'), ' ');
    return cleaned.length > 60 ? cleaned.substring(0, 60).trim() : cleaned;
  }

  static Future<String> allocatePath(String id, String url, {String? title}) async {
    final dir = await _downloadsDir();
    final ext = _extFromUrl(url);
    final safe = _safeName(title);
    final baseName = safe.isNotEmpty ? '$safe [$id]' : id;
    return '${dir.path}${Platform.pathSeparator}$baseName$ext';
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
