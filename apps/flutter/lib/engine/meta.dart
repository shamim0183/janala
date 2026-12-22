/// Posters, story, rating, cast — from Cinemeta (the free IMDb-based catalogue Stremio uses, no key),
/// same matching rules as apps/web/src/lib/meta.ts: the name must match on its own; the year only helps.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/parse.dart' show fold;
import '../core/types.dart';
import 'engine.dart' show dirUri;

String cinemeta = 'https://v3-cinemeta.strem.io';

Future<dynamic> metaJson(String url) async {
  try {
    final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 9));
    return r.statusCode == 200 ? jsonDecode(utf8.decode(r.bodyBytes)) : null;
  } catch (_) {
    return null;
  }
}

String _norm(String s) => fold(s).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
int? _yearOf(Map m) => int.tryParse('${m['releaseInfo'] ?? m['year'] ?? ''}'.padRight(4).substring(0, 4).trim());

double _overlap(String a, String b) {
  final A = a.split(' ').where((w) => w.isNotEmpty).toSet();
  final B = b.split(' ').where((w) => w.isNotEmpty).toSet();
  if (A.isEmpty || B.isEmpty) return 0;
  return A.where(B.contains).length / (A.length > B.length ? A.length : B.length);
}

Map? pickCinemeta(List list, String q, int? year) {
  final nq = _norm(q);
  Map? best;
  var bestScore = -1;
  for (final m in list.take(12).whereType<Map>()) {
    final n = _norm('${m['name'] ?? ''}');
    final ov = _overlap(n, nq);
    final name = n == nq ? 10 : ((n.startsWith('$nq ') || nq.startsWith('$n ')) && ov >= 0.5 ? 5 : (ov >= 0.75 ? 4 : 0));
    if (name == 0) continue;
    var score = name;
    final y = _yearOf(m);
    if (year != null && y != null) score += y == year ? 6 : ((y - year).abs() == 1 ? 3 : -8);
    if (score > bestScore) {
      best = m;
      bestScore = score;
    }
  }
  return bestScore >= 4 ? best : null;
}

String? _https(dynamic v) => v is String && v.isNotEmpty ? v.replaceFirst(RegExp('^http:'), 'https:') : null;

/// Best available details: Cinemeta first (no key), then Janala's directory (TMDB) — new releases are
/// often missing from Cinemeta, and without this they showed a blank cover.
Future<Meta?> fetchMeta(String q, int? year, String type) async {
  final a = await _cinemetaMeta(q, year, type);
  if (a != null && a.poster != null && a.overview != null) return a;
  Meta? b;
  final j = await metaJson(dirUri('/v1/meta?q=${Uri.encodeComponent(q)}&t=${type == 'series' ? 'series' : 'movie'}${year != null ? '&y=$year' : ''}').toString());
  if (j is Map && j['title'] != null) b = Meta.fromJson(Map<String, dynamic>.from(j));
  if (a == null) return b;
  if (b == null) return a;
  return Meta(
    imdbId: a.imdbId,
    title: a.title ?? b.title,
    year: a.year ?? b.year,
    poster: a.poster ?? b.poster,
    backdrop: a.backdrop ?? b.backdrop,
    overview: a.overview ?? b.overview,
    rating: a.rating ?? b.rating,
    genres: a.genres.isNotEmpty ? a.genres : b.genres,
    cast: a.cast,
    director: a.director,
    runtime: a.runtime,
    trailer: a.trailer,
  );
}

Future<Meta?> _cinemetaMeta(String q, int? year, String type) async {
  final kind = type == 'series' ? 'series' : 'movie';
  final s = await metaJson('$cinemeta/catalog/$kind/top/search=${Uri.encodeComponent(q)}.json');
  final hit = s is Map && s['metas'] is List ? pickCinemeta(s['metas'] as List, q, year) : null;
  if (hit == null) return null;
  final fullJ = await metaJson('$cinemeta/meta/$kind/${hit['id']}.json');
  final full = fullJ is Map && fullJ['meta'] is Map ? fullJ['meta'] as Map : hit;
  final rating = double.tryParse('${full['imdbRating'] ?? ''}') ?? 0;
  List<String> l(dynamic v) => v is List ? v.map((e) => '$e').toList() : (v is String && v.isNotEmpty ? [v] : const []);
  final trailers = full['trailerStreams'];
  return Meta(
    imdbId: '${hit['id']}',
    title: full['name'] as String?,
    year: _yearOf(full) ?? year,
    poster: _https(full['poster']),
    backdrop: _https(full['background']),
    overview: full['description'] as String?,
    rating: rating > 0 ? (rating * 10).round() / 10 : null,
    genres: l(full['genres'] ?? full['genre']),
    cast: l(full['cast']).take(6).toList(),
    director: l(full['director']).take(2).toList(),
    runtime: full['runtime'] as String?,
    trailer: trailers is List && trailers.isNotEmpty && trailers.first is Map ? (trailers.first as Map)['ytId'] as String? : null,
  );
}
