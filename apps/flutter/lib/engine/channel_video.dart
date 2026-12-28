library;

import '../core/http.dart';

/// Is there video behind this playlist? Its newest piece is asked for (two bytes, nothing more is downloaded). Some
/// channels keep a playlist up while the video itself is off or shut to this internet: they look fine and only load.
/// Only a clear "no" counts; no answer says nothing.
Future<bool> videoAnswers(HttpFn http, String url, String text, [int deep = 0]) async {
  if (!text.trimLeft().startsWith('#EXTM3U')) return true; // the stream itself
  final lines = [for (final l in text.split('\n')) if (l.trim().isNotEmpty && !l.startsWith('#')) l.trim()];
  if (lines.isEmpty) return true;
  final master = text.contains('#EXT-X-STREAM-INF');
  try {
    final to = Uri.parse(url).resolve(master ? lines.first : lines.last).toString();
    final r = await http(HttpReq(to, headers: {'User-Agent': 'VLC/3.0.18', if (!master) 'Range': 'bytes=0-1'}, timeout: const Duration(seconds: 4), maxBytes: master ? 524288 : 2));
    if (r.status >= 400) return r.status == 416;
    return !master || deep > 1 ? true : await videoAnswers(http, r.url.isEmpty ? to : r.url, r.text, deep + 1);
  } catch (_) {
    return true;
  }
}
