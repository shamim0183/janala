/// Local Wi-Fi Hub HTTP server (`dart:io`) for Android & Desktop builds of Janala Next.
/// Shares the host device's scanned BDIX catalog & Live TV over LAN Wi-Fi so any iPhone, iPad,
/// or browser on the same Wi-Fi can watch without a Mac or PC.
///
/// Security:
///  - Never acts as an open proxy: `/stream/<tok>`, `/hls/<tok>`, and `/img/<tok>` ONLY serve
///    URLs previously registered from Janala's own resolved catalog/channels (or sub-URIs inside
///    a registered HLS playlist). Arbitrary URLs return 404.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/catalog.dart';
import '../core/types.dart';
import '../ui/app.dart';
import 'engine.dart';
import 'wifi_hub_html.dart';

class WifiHub {
  static bool get supported => true;

  static final running = ValueNotifier<bool>(false);
  static final url = ValueNotifier<String>('');
  static final clients = ValueNotifier<int>(0);
  static final error = ValueNotifier<String>('');

  static HttpServer? _server;
  static HttpClient? _http;
  static final _rand = Random.secure();
  static const _alpha = 'abcdefghjkmnpqrstuvwxyz23456789';

  // Bounded LRU maps: token -> target URL, and URL -> token (dedup)
  static final LinkedHashMap<String, String> _tokToUrl = LinkedHashMap();
  static final Map<String, String> _urlToTok = {};
  static final Map<String, int> _seenClients = {};
  static const _maxTokens = 4000;

  /// Test-only hook: lets unit tests inspect or register stream tokens without hitting external servers.
  @visibleForTesting
  static String registerUrlForTest(String targetUrl) => _registerUrl(targetUrl);

  @visibleForTesting
  static int get boundPort => _server?.port ?? 0;

  static String _registerUrl(String targetUrl) {
    final existing = _urlToTok[targetUrl];
    if (existing != null && _tokToUrl.containsKey(existing)) return existing;
    while (_tokToUrl.length >= _maxTokens) {
      final oldestKey = _tokToUrl.keys.first;
      final oldestUrl = _tokToUrl.remove(oldestKey);
      if (oldestUrl != null) _urlToTok.remove(oldestUrl);
    }
    final tok = List.generate(14, (_) => _alpha[_rand.nextInt(_alpha.length)]).join();
    _tokToUrl[tok] = targetUrl;
    _urlToTok[targetUrl] = tok;
    return tok;
  }

  static Future<String> detectLanIp() async {
    try {
      final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      String? fallback;
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (ip.startsWith('169.254.') || ip.startsWith('127.')) continue;
          // Prefer standard home Wi-Fi subnets first (192.168.x.x, then 10.x.x.x, then 172.16-31.x.x)
          if (ip.startsWith('192.168.')) return ip;
          fallback ??= ip;
          if (ip.startsWith('10.') && !fallback.startsWith('192.168.')) fallback = ip;
        }
      }
      if (fallback != null) return fallback;
    } catch (_) {}
    return '127.0.0.1';
  }

  static Future<bool> start({int port = 8765, InternetAddress? bindAddress}) async {
    if (_server != null) return true;
    error.value = '';
    try {
      final addr = bindAddress ?? InternetAddress.anyIPv4;
      HttpServer srv;
      try {
        srv = await HttpServer.bind(addr, port, shared: true);
      } catch (_) {
        try {
          srv = await HttpServer.bind(addr, port + 1, shared: true);
        } catch (_) {
          srv = await HttpServer.bind(addr, 0, shared: true);
        }
      }
      _server = srv;
      _http = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15)
        ..autoUncompress = false;
      final hostIp = bindAddress != null && bindAddress.isLoopback ? '127.0.0.1' : await detectLanIp();
      url.value = 'http://$hostIp:${srv.port}';
      running.value = true;
      srv.listen(_handle, onError: (_) {});
      return true;
    } catch (e) {
      error.value = '$e';
      running.value = false;
      return false;
    }
  }

  static Future<void> stop() async {
    final s = _server;
    _server = null;
    try {
      await s?.close(force: true);
    } catch (_) {}
    _http?.close(force: true);
    _http = null;
    _tokToUrl.clear();
    _urlToTok.clear();
    _seenClients.clear();
    clients.value = 0;
    url.value = '';
    running.value = false;
  }

  static void _trackClient(HttpRequest req) {
    final ip = req.connectionInfo?.remoteAddress.address ?? '';
    if (ip.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _seenClients[ip] = now;
    _seenClients.removeWhere((_, at) => now - at > 5 * 60 * 1000);
    if (clients.value != _seenClients.length) clients.value = _seenClients.length;
  }

  static Future<void> _handle(HttpRequest req) async {
    _trackClient(req);
    final res = req.response;
    res.headers.set('Access-Control-Allow-Origin', '*');
    res.headers.set('Access-Control-Allow-Headers', 'Range, Content-Type');
    res.headers.set('Access-Control-Expose-Headers', 'Content-Range, Content-Length, Accept-Ranges');
    if (req.method == 'OPTIONS') {
      res.statusCode = 204;
      await res.close();
      return;
    }

    final path = req.uri.path;
    try {
      if (path == '/' || path == '/index.html') {
        res.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
        res.headers.set('Cache-Control', 'no-store');
        res.write(kWifiHubHtml);
        await res.close();
        return;
      }
      if (path == '/api/home') {
        await _sendJson(res, _buildHome());
        return;
      }
      if (path == '/api/row') {
        // "See all" for one Home row, 60 at a time (?id=new-movies&skip=0)
        final id = req.uri.queryParameters['id'] ?? '';
        final skip = int.tryParse(req.uri.queryParameters['skip'] ?? '') ?? 0;
        final row = _fullRows().where((x) => x.id == id).firstOrNull;
        final items = row?.items ?? const <Title>[];
        await _sendJson(res, {
          'total': items.length,
          'items': items.skip(skip).take(60).map(_cardJson).toList(),
        });
        return;
      }
      if (path == '/api/search') {
        final q = req.uri.queryParameters['q'] ?? '';
        final found = q.trim().isEmpty ? const <Title>[] : Engine.find(q).take(60).toList();
        await _sendJson(res, {'items': found.map(_cardJson).toList()});
        return;
      }
      if (path == '/api/live') {
        await _sendJson(res, _buildLive());
        return;
      }
      if (path == '/api/title') {
        final k = req.uri.queryParameters['k'] ?? '';
        final tt = Engine.byKey(k);
        if (tt == null) {
          res.statusCode = 404;
          await _sendJson(res, {'error': 'Not found'});
          return;
        }
        await _sendJson(res, await _buildTitle(tt));
        return;
      }
      if (path == '/api/channel') {
        final id = req.uri.queryParameters['id'] ?? '';
        final ch = Engine.channels.value.where((c) => c.id == id).firstOrNull;
        if (ch == null) {
          res.statusCode = 404;
          await _sendJson(res, {'error': 'Channel not found'});
          return;
        }
        final fresh = await Engine.channelUrl(ch);
        final isHls = RegExp(r'\.m3u8(\?|$)|/hls/|format=m3u8', caseSensitive: false).hasMatch(fresh);
        final tok = _registerUrl(fresh);
        await _sendJson(res, {'url': isHls ? '/hls/$tok' : '/stream/$tok', 'hls': isHls});
        return;
      }
      if (path.startsWith('/stream/')) {
        final tok = path.substring(8);
        final target = _tokToUrl[tok];
        if (target == null) {
          res.statusCode = 404;
          await res.close();
          return;
        }
        await _proxyStream(req, res, target);
        return;
      }
      if (path.startsWith('/hls/')) {
        final tok = path.substring(5);
        final target = _tokToUrl[tok];
        if (target == null) {
          res.statusCode = 404;
          await res.close();
          return;
        }
        await _proxyHls(res, target);
        return;
      }
      if (path.startsWith('/img/')) {
        final tok = path.substring(5);
        final target = _tokToUrl[tok];
        if (target == null) {
          res.statusCode = 404;
          await res.close();
          return;
        }
        await _proxyImage(res, target);
        return;
      }
      res.statusCode = 404;
      await res.close();
    } catch (_) {
      try {
        res.statusCode = 502;
        await res.close();
      } catch (_) {}
    }
  }

  static Future<void> _sendJson(HttpResponse res, Object data) async {
    res.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    res.headers.set('Cache-Control', 'no-store');
    res.write(jsonEncode(data));
    await res.close();
  }

  static String? _imgProxyUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('https://')) return raw; // HTTPS posters (TMDB/Cinemeta) load directly in Safari
    final tok = _registerUrl(raw);
    return '/img/$tok';
  }

  static Map<String, dynamic> _cardJson(Title tt) => {
        'key': tt.key,
        'name': tt.name,
        'type': tt.type,
        if (tt.year != null) 'year': tt.year,
        if (tt.quality != null) 'q': tt.quality,
        if (tt.image != null) 'img': _imgProxyUrl(tt.image),
      };

  static List<Shelf>? _rowsCache;
  static int _rowsAt = 0;

  /// every Home row with ALL its titles (for "See all"), rebuilt at most once a minute
  static List<Shelf> _fullRows() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_rowsCache == null || now - _rowsAt > 60000) {
      _rowsCache = buildRows(Engine.catalog.value, perRow: 1 << 30, continueKeys: Progress.continueKeys(), lists: [
        ('later', 'Watch later', 'পরে দেখব', MyLists.keys('later')),
        ('fav', 'Favourites', 'পছন্দের', MyLists.keys('fav')),
      ]);
      _rowsAt = now;
    }
    return _rowsCache!;
  }

  static Map<String, dynamic> _buildHome() {
    final cat = Engine.catalog.value;
    final shelves = buildRows(cat, perRow: 24, continueKeys: Progress.continueKeys(), lists: [
      ('later', 'Watch later', 'পরে দেখব', MyLists.keys('later')),
      ('fav', 'Favourites', 'পছন্দের', MyLists.keys('fav')),
    ]);
    return {
      'total': cat.length,
      'channels': Engine.channels.value.length,
      'rows': [
        for (final s in shelves)
          if (s.items.isNotEmpty)
            {
              'id': s.id,
              'en': s.title,
              'bn': s.titleBn,
              'items': s.items.map(_cardJson).toList(),
            },
      ],
    };
  }

  static Map<String, dynamic> _buildLive() {
    final chs = Engine.channels.value;
    const priority = ['Sports', 'Bangla', 'News', 'Entertainment', 'Movies', 'Hindi', 'English', 'Kids'];
    final cats = <String>{};
    for (final c in chs) {
      if ((c.category ?? '').isNotEmpty) cats.add(c.category!);
    }
    final sortedCats = cats.toList()
      ..sort((a, b) {
        final ia = priority.indexWhere((p) => a.toLowerCase().contains(p.toLowerCase()));
        final ib = priority.indexWhere((p) => b.toLowerCase().contains(p.toLowerCase()));
        if (ia >= 0 && ib >= 0) return ia.compareTo(ib);
        if (ia >= 0) return -1;
        if (ib >= 0) return 1;
        return a.compareTo(b);
      });
    return {
      'categories': sortedCats,
      'channels': [
        for (final c in chs)
          {
            'id': c.id,
            'name': c.name,
            'cat': c.category ?? 'Live',
            if (c.logo != null) 'logo': _imgProxyUrl(c.logo),
          },
      ],
    };
  }

  static Map<String, dynamic> _fileJson(MediaFile f, String serverName) {
    final isHls = f.format == 'hls' || RegExp(r'\.m3u8(\?|$)', caseSensitive: false).hasMatch(f.url);
    final tok = _registerUrl(f.url);
    final parts = [
      if (f.quality != null && f.quality!.isNotEmpty) f.quality!,
      if (f.size != null && f.size! > 0) fmtSize(f.size),
      if (serverName.isNotEmpty) serverName,
    ];
    return {
      'name': f.name,
      'label': parts.isEmpty ? 'Stream' : parts.join(' · '),
      'url': isHls ? '/hls/$tok' : '/stream/$tok',
    };
  }

  static Future<Map<String, dynamic>> _buildTitle(Title tt) async {
    final resolved = await Engine.resolve(tt);
    final files = <Map<String, dynamic>>[];
    final epMap = <String, Map<String, dynamic>>{};

    for (final (sv, res) in resolved) {
      for (final f in res.files) {
        files.add(_fileJson(f, sv.name));
      }
      for (final ep in res.episodes ?? const <Episode>[]) {
        final k = '${ep.season}:${ep.episode}';
        final entry = epMap.putIfAbsent(k, () => {'s': ep.season, 'e': ep.episode, 'title': ep.title, 'files': <Map<String, dynamic>>[]});
        for (final f in ep.files) {
          (entry['files'] as List<Map<String, dynamic>>).add(_fileJson(f, sv.name));
        }
      }
    }
    final episodes = epMap.values.toList()
      ..sort((a, b) {
        final cs = (a['s'] as int).compareTo(b['s'] as int);
        return cs != 0 ? cs : (a['e'] as int).compareTo(b['e'] as int);
      });

    return {
      'key': tt.key,
      'name': tt.name,
      'type': tt.type,
      if (tt.year != null) 'year': tt.year,
      if (tt.meta?.rating != null) 'rating': tt.meta!.rating!.toStringAsFixed(1),
      if (tt.meta?.runtime != null) 'runtime': tt.meta!.runtime,
      if (tt.meta?.overview != null) 'overview': tt.meta!.overview,
      if (tt.image != null) 'img': _imgProxyUrl(tt.image),
      'files': files,
      'episodes': episodes,
    };
  }

  /// Range-aware streaming proxy with zero full-file buffering.
  static Future<void> _proxyStream(HttpRequest req, HttpResponse res, String targetUrl) async {
    final client = _http;
    if (client == null) {
      res.statusCode = 503;
      await res.close();
      return;
    }
    final upReq = await client.openUrl(req.method == 'HEAD' ? 'HEAD' : 'GET', Uri.parse(targetUrl));
    final range = req.headers.value(HttpHeaders.rangeHeader);
    if (range != null && range.isNotEmpty) upReq.headers.set(HttpHeaders.rangeHeader, range);
    upReq.headers.set(HttpHeaders.userAgentHeader, 'Janala/1.0');
    final upRes = await upReq.close().timeout(const Duration(seconds: 20));

    res.statusCode = upRes.statusCode;
    res.headers.set('Accept-Ranges', upRes.headers.value('accept-ranges') ?? 'bytes');
    final ct = upRes.headers.value(HttpHeaders.contentTypeHeader);
    if (ct != null) {
      res.headers.set(HttpHeaders.contentTypeHeader, ct);
    } else if (targetUrl.toLowerCase().contains('.mp4')) {
      res.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
    } else if (targetUrl.toLowerCase().contains('.ts')) {
      res.headers.set(HttpHeaders.contentTypeHeader, 'video/mp2t');
    }
    final cr = upRes.headers.value(HttpHeaders.contentRangeHeader);
    if (cr != null) res.headers.set(HttpHeaders.contentRangeHeader, cr);
    if (upRes.contentLength >= 0) res.contentLength = upRes.contentLength;

    if (req.method == 'HEAD') {
      await upRes.drain<void>();
      await res.close();
      return;
    }
    try {
      await upRes.pipe(res);
    } catch (_) {
      // client disconnected mid-stream (normal on seek/close)
      try {
        await res.close();
      } catch (_) {}
    }
  }

  /// HLS `.m3u8` proxy: rewrites segment and sub-playlist URIs into local `/hls/` & `/stream/` tokens
  /// so iPhone Safari native HLS plays CORS-blocked BDIX IPTV channels smoothly.
  static Future<void> _proxyHls(HttpResponse res, String targetUrl) async {
    final client = _http;
    if (client == null) {
      res.statusCode = 503;
      await res.close();
      return;
    }
    final baseUri = Uri.parse(targetUrl);
    final upReq = await client.getUrl(baseUri);
    upReq.headers.set(HttpHeaders.userAgentHeader, 'Janala/1.0');
    final upRes = await upReq.close().timeout(const Duration(seconds: 15));
    if (upRes.statusCode >= 400) {
      res.statusCode = upRes.statusCode;
      await upRes.drain<void>();
      await res.close();
      return;
    }
    final body = await utf8.decoder.bind(upRes).join();
    final rewritten = rewriteHlsManifest(body, baseUri);
    res.statusCode = 200;
    res.headers.set(HttpHeaders.contentTypeHeader, 'application/vnd.apple.mpegurl; charset=utf-8');
    res.headers.set('Cache-Control', 'no-store');
    res.write(rewritten);
    await res.close();
  }

  @visibleForTesting
  static String rewriteHlsManifest(String manifest, Uri baseUri) {
    final out = StringBuffer();
    for (final rawLine in const LineSplitter().convert(manifest)) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        out.writeln();
      } else if (line.startsWith('#')) {
        // Rewrite URI="..." attributes inside #EXT-X-KEY or #EXT-X-MEDIA tags
        final updated = line.replaceAllMapped(RegExp(r'URI="([^"]+)"'), (m) {
          final resolved = baseUri.resolve(m.group(1)!).toString();
          final isPl = RegExp(r'\.m3u8(\?|$)', caseSensitive: false).hasMatch(resolved);
          final tok = _registerUrl(resolved);
          return 'URI="${isPl ? '/hls/$tok' : '/stream/$tok'}"';
        });
        out.writeln(updated);
      } else {
        final resolved = baseUri.resolve(line).toString();
        final isPl = RegExp(r'\.m3u8(\?|$)', caseSensitive: false).hasMatch(resolved);
        final tok = _registerUrl(resolved);
        out.writeln(isPl ? '/hls/$tok' : '/stream/$tok');
      }
    }
    return out.toString();
  }

  static Future<void> _proxyImage(HttpResponse res, String targetUrl) async {
    final client = _http;
    if (client == null) {
      res.statusCode = 503;
      await res.close();
      return;
    }
    final upReq = await client.getUrl(Uri.parse(targetUrl));
    final upRes = await upReq.close().timeout(const Duration(seconds: 10));
    res.statusCode = upRes.statusCode;
    final ct = upRes.headers.value(HttpHeaders.contentTypeHeader);
    if (ct != null) res.headers.set(HttpHeaders.contentTypeHeader, ct);
    res.headers.set('Cache-Control', 'public, max-age=86400');
    try {
      await upRes.pipe(res);
    } catch (_) {
      try {
        await res.close();
      } catch (_) {}
    }
  }
}
