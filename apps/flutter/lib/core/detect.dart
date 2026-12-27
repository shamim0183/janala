/// What kind of server is at this address? (port of packages/core/src/detect.ts, for the kinds
/// this app reads: h5ai, autoindex, Emby, Jellyfin, live TV panels, m3u playlists)
library;

import 'dart:convert';

import 'http.dart';
import 'net.dart';
import 'types.dart';

String _cleanName(String title, String url, String fallback) {
  final t = title.replaceAll(RegExp(r'\s*[-|–:]\s*(powered by.*|index.*|home)$', caseSensitive: false), '').replaceAll(RegExp(r'^index of\s*', caseSensitive: false), '').trim();
  final generic = RegExp(r'^(index|home|welcome|h5ai|directory|files?|ftp|untitled|document|nginx|apache.*|it works!?|/)$', caseSensitive: false).hasMatch(t);
  if (fallback.isNotEmpty) return fallback;
  return (t.isNotEmpty && !generic && t.length < 60) ? t : Uri.parse(url).host;
}

String _title(String html) => (RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false).firstMatch(html)?[1] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// a list of channels; some have a few lines before #EXTM3U, or go straight to the first channel
bool isChannelList(String text) =>
    RegExp(r'^\s*#EXT(M3U|INF)', multiLine: true).hasMatch(text.length > 4000 ? text.substring(0, 4000) : text);

/// some playlist servers answer only TV players; the lists themselves are read this way too
const playerHeaders = {'User-Agent': 'VLC/3.0.18'};

/// null when nothing this app can read answers there
Future<ServerEntry?> detectServer(Ctx ctx, String input, {String name = '', String source = 'discovered'}) async {
  final String url;
  try {
    url = normalizeUrl(input);
  } catch (_) {
    return null;
  }
  if (!isAllowedServerUrl(url)) return null;
  final HttpRes res;
  try {
    res = await ctx.http(HttpReq(url, headers: RegExp(r'm3u|playlist|get\.php', caseSensitive: false).hasMatch(url) ? playerHeaders : null, timeout: const Duration(seconds: 6)));
  } catch (_) {
    return null;
  }
  return detectFrom(ctx, url, res, name: name, source: source);
}

/// The same from an answer that is already here ([res], asked at [url]): what the viewer's test saw is what gets added.
Future<ServerEntry?> detectFrom(Ctx ctx, String url, HttpRes res, {String name = '', String source = 'discovered'}) async {
  if (res.status >= 400 && res.status != 401 && res.status != 403) return null;
  final fin = res.url.isNotEmpty ? res.url : url;
  final text = res.text;
  final base = origin(fin);
  final nm = _cleanName(_title(text), fin, name);
  final path = Uri.parse(fin).path;
  final roots = path != '/' && path.endsWith('/') ? [Uri.decodeFull(path)] : <String>[];
  ServerEntry make(String kind, String u, {List<String>? r}) => ServerEntry(id: serverIdFor(u), url: u, kind: kind, name: nm, roots: [...?r], source: source);

  if (isChannelList(text)) return make('m3u', fin);
  if (RegExp(r'channel_logo|/api/channels|LiveTV', caseSensitive: false).hasMatch(text)) {
    try {
      final r = await ctx.http(HttpReq('${base}api/channels', timeout: const Duration(seconds: 6)));
      final j = jsonDecode(r.text);
      if (j is List && j.isNotEmpty) return make('livetv', base);
    } catch (_) {}
  }
  if (RegExp('h5ai', caseSensitive: false).hasMatch(text)) return make('h5ai', base, r: roots);
  if (RegExp(r'<(title|h1)>\s*Index of\s*/', caseSensitive: false).hasMatch(text)) return make('autoindex', base, r: roots);
  for (final (kind, p) in const [('jellyfin', 'System/Info/Public'), ('emby', 'emby/System/Info/Public')]) {
    try {
      final r = await ctx.http(HttpReq('$base$p', timeout: const Duration(seconds: 5)));
      if (r.status >= 400) continue;
      final j = jsonDecode(r.text);
      if (j is Map && (j['Id'] != null || j['ServerName'] != null)) {
        final k = RegExp('emby', caseSensitive: false).hasMatch('${j['ProductName'] ?? ''}') || kind == 'emby' ? 'emby' : 'jellyfin';
        final s = make(k, base);
        if (name.isEmpty && j['ServerName'] is String) s.name = j['ServerName'] as String;
        return s;
      }
    } catch (_) {}
  }
  return null;
}
