import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'engine.dart';

/// The website link shown in the app (Share Janala). janalabd.cv is the nice name, but a domain can lapse;
/// the workers.dev address is Cloudflare's own and never does. So: ask workers.dev which link to use, check
/// that link really answers as Janala, and fall back to workers.dev if it doesn't. Remembered, so sharing
/// works offline too. (Same logic as Normal Janala's lib/siteLink.ts.)
class SiteLink {
  static const preferred = 'https://janalabd.cv';
  static const fallback = 'https://janala.janala-bd.workers.dev';
  static const _recheck = Duration(hours: 12);

  static String get url => Engine.prefs.getString('site:url') ?? preferred;

  static Future<Map<String, dynamic>?> _get(String base) async {
    try {
      final r = await http.get(Uri.parse('$base/site.json?t=${DateTime.now().millisecondsSinceEpoch}')).timeout(const Duration(seconds: 6));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body);
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    }
  }

  /// At most twice a day. Offline or Cloudflare unreachable → keep the remembered link.
  static Future<void> refresh({bool force = false}) async {
    final at = Engine.prefs.getInt('site:at') ?? 0;
    if (!force && DateTime.now().millisecondsSinceEpoch - at < _recheck.inMilliseconds) return;
    final cfg = await _get(fallback);
    if (cfg == null || cfg['app'] != 'janala') return;
    final s = cfg['share'];
    final want = s is String && s.startsWith('https://') ? s.replaceAll(RegExp(r'/+$'), '') : preferred;
    var ok = want == fallback;
    if (!ok) ok = (await _get(want))?['app'] == 'janala'; // a lapsed or parked domain won't answer like this
    await Engine.prefs.setString('site:url', ok ? want : fallback);
    await Engine.prefs.setInt('site:at', DateTime.now().millisecondsSinceEpoch);
  }
}
