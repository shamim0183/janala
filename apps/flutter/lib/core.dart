import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const bg = Color(0xFF07070A);
const card = Color(0xFF16161D);
const accent = Color(0xFFE50914);

/// Janala's Stremio addon: movies, series and live TV that work on the caller's ISP.
const base = 'https://janala-directory.janala-bd.workers.dev/stremio';

/// The same lists as static files, rebuilt every 2 hours (free and unlimited on Cloudflare,
/// unlike the worker above). Lists come from here; only a title page and Play ask the worker.
const cdn = 'https://janala-catalog.janala-bd.workers.dev/v1';

class App {
  static late SharedPreferences prefs;
  static bool tv = false;
  static final lang = ValueNotifier<String>('en');

  /// bumped when watch progress changes (home refreshes "Continue watching")
  static final changed = ValueNotifier<int>(0);

  /// true while Janala's server can't be reached / answers with an error (screens show a Retry bar)
  static final failed = ValueNotifier<bool>(false);

  /// bumped by "Retry": every list loads again
  static final reload = ValueNotifier<int>(0);

  static void retry() {
    failed.value = false;
    reload.value++;
  }

  static Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    lang.value = prefs.getString('lang') ?? 'en';
    try {
      if (Platform.isAndroid) {
        final f = (await DeviceInfoPlugin().androidInfo).systemFeatures;
        tv = f.contains('android.software.leanback') || f.contains('android.hardware.type.television');
      }
    } catch (_) {}
  }

  static void setLang(String l) {
    lang.value = l;
    prefs.setString('lang', l);
  }
}

/// English / Bangla text
String t(String en, String bn) => App.lang.value == 'bn' ? bn : en;

double get pad => App.tv ? 48 : 16;
double get posterW => App.tv ? 150 : 112;

String fmt(int s) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

String typeLabel(String type) =>
    type == 'series' ? t('Series', 'সিরিজ') : (type == 'tv' ? t('Live TV', 'লাইভ টিভি') : t('Movie', 'মুভি'));

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 3)));

String? _s(dynamic v) => v == null || '$v'.isEmpty ? null : '$v';

class Episode {
  final String id, title;
  final int season, episode;
  Episode.fromJson(Map<String, dynamic> j)
      : id = '${j['id']}',
        title = '${j['title'] ?? ''}',
        season = (j['season'] as num?)?.toInt() ?? 1,
        episode = (j['episode'] as num?)?.toInt() ?? 1;
}

class Meta {
  final String id, type, name;
  final String? poster, background, description, info, group;
  final List<Episode> videos;
  final double? progress;

  Meta.fromJson(Map<String, dynamic> j)
      : id = '${j['id']}',
        type = '${j['type'] ?? 'movie'}',
        name = '${j['name'] ?? ''}',
        poster = _s(j['poster']),
        background = _s(j['background']) ?? _s(j['poster']),
        description = _s(j['description']),
        info = _s(j['releaseInfo'] ?? j['year']),
        group = _s(j['group']),
        videos = ((j['videos'] as List?) ?? const [])
            .whereType<Map>()
            .map((v) => Episode.fromJson(Map<String, dynamic>.from(v)))
            .toList(),
        progress = (j['pos'] is num && j['dur'] is num && (j['dur'] as num) > 0)
            ? ((j['pos'] as num) / (j['dur'] as num)).clamp(0.0, 1.0).toDouble()
            : null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'name': name,
        'poster': poster,
        'background': background,
        'description': description,
        'releaseInfo': info,
      };
}

class Sub {
  final String url, lang;
  const Sub(this.url, this.lang);
}

class Source {
  final String name, title;
  final String? url;
  final List<Sub> subs;
  Source.fromJson(Map<String, dynamic> j)
      : name = '${j['name'] ?? ''}'.replaceAll('\n', ' '),
        title = '${j['title'] ?? ''}',
        url = _s(j['url']),
        subs = ((j['subtitles'] as List?) ?? const [])
            .whereType<Map>()
            .map((s) => Sub('${s['url']}', '${s['lang'] ?? ''}'))
            .toList();
}

class Api {
  static dynamic cached(String url) {
    final c = App.prefs.getString('c:$url');
    if (c == null) return null;
    try {
      return jsonDecode(c);
    } catch (_) {
      return null;
    }
  }

  static bool _plain = false; // this device can't do https to the server (old TV certificates) → use http

  static Future<dynamic> _fetch(String url) async {
    final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
    return utf8.decode(r.bodyBytes);
  }

  /// [keep]: remember the answer, so the next start shows it instantly (and offline).
  /// Returns null when the server couldn't answer and nothing was saved; then [App.failed] turns on.
  /// [quiet]: a failure doesn't show the Retry bar (the caller has another way to load).
  static Future<dynamic> get(String url, {bool keep = false, bool quiet = false}) async {
    String? body;
    try {
      body = await _fetch(_plain && url.startsWith('https:') ? 'http:${url.substring(6)}' : url);
    } on HttpException {
      // the server answered with an error: http won't change that
    } catch (_) {
      if (!_plain && url.startsWith('https:')) {
        try {
          body = await _fetch('http:${url.substring(6)}');
          _plain = true;
        } catch (_) {}
      }
    }
    if (body != null) {
      try {
        final j = jsonDecode(body);
        if (keep) App.prefs.setString('c:$url', body);
        if (App.failed.value && !quiet) App.failed.value = false;
        return j;
      } catch (_) {}
    }
    final c = keep ? cached(url) : null;
    if (c == null && !quiet && !App.failed.value) App.failed.value = true;
    return c;
  }

  static String catalogUrl(String type, String id, {String? genre, String? search}) {
    final ex = [
      if (genre != null) 'genre=${Uri.encodeComponent(genre)}',
      if (search != null) 'search=${Uri.encodeComponent(search)}',
    ];
    return '$base/catalog/$type/$id${ex.isEmpty ? '' : '/${ex.join('&')}'}.json';
  }

  static List<Meta> metas(dynamic j) => j is Map && j['metas'] is List
      ? (j['metas'] as List).whereType<Map>().map((m) => Meta.fromJson(Map<String, dynamic>.from(m))).toList()
      : <Meta>[];

  /// null = couldn't load (no saved copy either); [] = the server really has nothing
  static Future<List<Meta>?> catalog(String url, {bool keep = true}) async {
    final j = await get(url, keep: keep);
    return j == null ? null : metas(j);
  }

  // ── static lists (cdn) ──
  static final _mem = <String, (DateTime, Map<String, List<Meta>>)>{};

  static Map<String, List<Meta>>? _rows(dynamic j) {
    if (j is! Map || j['rows'] is! Map) return null;
    return (j['rows'] as Map).map((k, v) => MapEntry('$k', metas({'metas': v})));
  }

  /// what's already here: this session's copy, else the copy saved last time (null = nothing yet)
  static Map<String, List<Meta>>? bundleNow(String file) => _mem[file]?.$2 ?? _rows(cached('$cdn/$file'));

  /// true when this session already loaded [file] in the last 10 minutes (no need to ask again)
  static bool bundleFresh(String file) {
    final m = _mem[file];
    return m != null && DateTime.now().difference(m.$1) < const Duration(minutes: 10);
  }

  /// one static file = a whole screen of rows. null = couldn't load (caller falls back to the worker)
  static Future<Map<String, List<Meta>>?> bundle(String file) async {
    final r = _rows(await get('$cdn/$file', keep: true, quiet: true));
    // an empty file means the catalog isn't built yet: use the worker instead
    if (r == null || r.values.every((l) => l.isEmpty)) return null;
    _mem[file] = (DateTime.now(), r);
    return r;
  }

  static Future<Meta?> meta(String type, String id) async {
    final j = await get('$base/meta/$type/${Uri.encodeComponent(id)}.json');
    return j is Map && j['meta'] is Map ? Meta.fromJson(Map<String, dynamic>.from(j['meta'] as Map)) : null;
  }

  static Future<List<Source>> streams(String type, String id) async {
    final j = await get('$base/stream/$type/${Uri.encodeComponent(id)}.json');
    return j is Map && j['streams'] is List
        ? (j['streams'] as List).whereType<Map>().map((s) => Source.fromJson(Map<String, dynamic>.from(s))).toList()
        : <Source>[];
  }
}

/// Resume positions and the "Continue watching" row
class Progress {
  static List<Map<String, dynamic>> list() {
    try {
      return (jsonDecode(App.prefs.getString('cw') ?? '[]') as List)
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static int pos(String key) => App.prefs.getInt('pos:$key') ?? 0;

  static void save(String key, int pos, int dur, Map<String, dynamic>? meta) {
    if (dur <= 0) return;
    final done = pos > dur - 120 || pos > dur * 0.95;
    App.prefs.setInt('pos:$key', done ? 0 : pos);
    if (meta == null) return;
    final l = list()..removeWhere((m) => m['id'] == meta['id']);
    if (!done && pos >= 60) l.insert(0, {...meta, 'pos': pos, 'dur': dur});
    App.prefs.setString('cw', jsonEncode(l.take(20).toList()));
  }
}
