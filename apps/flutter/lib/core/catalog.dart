/// Merges titles from every reachable server into one Netflix-style catalog
/// (port of packages/core/src/catalog.ts): the same movie on 4 servers = ONE card with 4 sources.
library;

import 'parse.dart';
import 'types.dart';

class Title {
  final String key;
  final String title;
  final int? year;
  final String type; // movie | series
  String? poster;
  final List<String> posterCandidates = [];
  int? addedAt;
  final List<String> categories = [];
  final List<String> tags = [];
  String? quality;
  int hits = 0;
  final List<RawItem> sources = [];
  Meta? meta;

  Title({required this.key, required this.title, this.year, required this.type});

  late final int _yearMs = year != null ? DateTime.utc(year!).millisecondsSinceEpoch : 0;
  int get freshnessScore => addedAt ?? _yearMs;

  String get name => meta?.title?.isNotEmpty == true ? meta!.title! : title;
  String? get image => poster ?? (posterCandidates.isEmpty ? null : posterCandidates.first);
}

const _qualityRank = {'2160p': 5, '1080p': 4, '720p': 3, '576p': 2, '480p': 1, '360p': 0};

List<Title> buildCatalog(Iterable<RawItem> items, [Map<String, Meta> metas = const {}]) {
  final map = <String, Title>{};
  for (final it in items) {
    if (it.title.isEmpty) continue;
    final key = titleKey(it.title, it.year, it.type);
    final t = map.putIfAbsent(key, () => Title(key: key, title: it.title, year: it.year, type: it.type));
    t.sources.add(it);
    if (t.poster == null && it.poster != null) t.poster = it.poster;
    for (final p in it.posterCandidates) {
      if (t.posterCandidates.length < 6) t.posterCandidates.add(p);
    }
    if (it.addedAt != null && (t.addedAt == null || it.addedAt! > t.addedAt!)) t.addedAt = it.addedAt;
    for (final c in it.categories) {
      if (!t.categories.contains(c)) t.categories.add(c);
    }
    for (final g in it.tags) {
      if (!t.tags.contains(g)) t.tags.add(g);
    }
    if (it.quality != null && (_qualityRank[it.quality] ?? -1) > (_qualityRank[t.quality ?? ''] ?? -1)) t.quality = it.quality;
    t.hits += it.hits;
  }
  for (final t in map.values) {
    final m = metas[t.key];
    if (m != null) applyMeta(t, m);
  }
  return map.values.toList();
}

const _genreToRow = {
  'Animation': 'Animation',
  'Documentary': 'Documentary',
  'Horror': 'Horror',
  'Comedy': 'Comedy',
  'Action': 'Action',
  'Thriller': 'Thriller',
  'Romance': 'Romance',
  'Science Fiction': 'Sci-Fi',
  'Sci-Fi': 'Sci-Fi',
  'Sci-Fi & Fantasy': 'Sci-Fi',
  'Crime': 'Crime',
  'Family': 'Family',
};

void applyMeta(Title t, Meta m) {
  t.meta = m;
  if (m.poster != null) t.poster = m.poster;
  for (final g in m.genres) {
    final cat = _genreToRow[g];
    if (cat != null && !t.categories.contains(cat)) t.categories.add(cat);
  }
}

/// Recency score: real "added" time if known, else release year (precomputed, zero DateTime allocations).
int freshness(Title t) => t.freshnessScore;

class Shelf {
  final String id, title, titleBn;
  final List<Title> items;
  const Shelf(this.id, this.title, this.titleBn, this.items);
}

typedef _Test = bool Function(Title t);
final List<(String, String, String, _Test)> rowDefs = [
  ('bangla', 'Bangla', 'বাংলা', (t) => t.categories.contains('Bangla')),
  ('hindi', 'Hindi', 'হিন্দি', (t) => t.categories.contains('Hindi')),
  ('english', 'Hollywood', 'হলিউড', (t) => t.categories.contains('English')),
  ('imdb', 'IMDb Top 250', 'IMDb টপ ২৫০', (t) => t.categories.contains('IMDb Top')),
  ('south', 'South Indian', 'সাউথ ইন্ডিয়ান', (t) => t.categories.contains('South Indian')),
  ('dual', 'Dual Audio', 'ডুয়াল অডিও', (t) => t.categories.contains('Dual Audio') || t.tags.contains('Dual Audio')),
  ('korean', 'Korean', 'কোরিয়ান', (t) => t.categories.contains('Korean')),
  ('animation', 'Animation & Kids', 'অ্যানিমেশন ও কিডস', (t) => t.categories.contains('Animation')),
  ('anime', 'Anime', 'অ্যানিমে', (t) => t.categories.contains('Anime')),
  ('action', 'Action', 'অ্যাকশন', (t) => t.categories.contains('Action')),
  ('thriller', 'Thriller & Crime', 'থ্রিলার', (t) => t.categories.contains('Thriller') || t.categories.contains('Crime')),
  ('comedy', 'Comedy', 'কমেডি', (t) => t.categories.contains('Comedy')),
  ('horror', 'Horror', 'হরর', (t) => t.categories.contains('Horror')),
  ('documentary', 'Documentary', 'ডকুমেন্টারি', (t) => t.categories.contains('Documentary')),
  ('foreign', 'World Cinema', 'বিশ্ব সিনেমা', (t) => t.categories.contains('Foreign')),
  ('4k', '4K Ultra HD', '৪কে', (t) => t.quality == '2160p' || t.categories.contains('4K')),
  ('wrestling', 'WWE & Wrestling', 'রেসলিং', (t) => t.categories.contains('Wrestling')),
  ('shows', 'TV Shows & Awards', 'টিভি শো', (t) => t.categories.contains('TV Shows')),
];

/// Home rows: continue watching, my lists, trending, new, then each category.
List<Shelf> buildRows(List<Title> catalog, {int perRow = 30, List<String> continueKeys = const [], List<(String, String, String, List<String>)> lists = const []}) {
  final byFresh = catalog.where((t) => !t.tags.contains('CAM')).toList()..sort((a, b) => freshness(b).compareTo(freshness(a)));
  final byKey = {for (final t in catalog) t.key: t};
  final rows = <Shelf>[];
  void add(String id, String en, String bn, Iterable<Title> items, [int min = 3]) {
    final l = items.take(perRow).toList();
    if (l.length >= min) rows.add(Shelf(id, en, bn, l));
  }

  add('continue', 'Continue watching', 'আবার দেখুন', continueKeys.map((k) => byKey[k]).whereType<Title>(), 1);
  for (final (id, en, bn, keys) in lists) {
    add(id, en, bn, keys.map((k) => byKey[k]).whereType<Title>(), 1);
  }
  final trending = catalog.where((t) => t.hits > 0).toList()..sort((a, b) => b.hits.compareTo(a.hits));
  add('trending', 'Trending now', 'এখন ট্রেন্ডিং', trending);
  add('new-movies', 'New movies', 'নতুন মুভি', byFresh.where((t) => t.type == 'movie'));
  add('new-series', 'New TV & web series', 'নতুন সিরিজ', byFresh.where((t) => t.type == 'series'));
  for (final (id, en, bn, test) in rowDefs) {
    add(id, en, bn, byFresh.where(test));
  }
  final top = catalog.where((t) => (t.meta?.rating ?? 0) >= 7.5).toList()..sort((a, b) => (b.meta!.rating!).compareTo(a.meta!.rating!));
  add('top', 'Top rated', 'সেরা রেটিং', top);
  return rows;
}

/// Category chips on the Movies / Series pages
const browseCats = [
  ('all', 'All', 'সব'),
  ('Bangla', 'Bangla', 'বাংলা'),
  ('Hindi', 'Hindi', 'হিন্দি'),
  ('English', 'English', 'ইংরেজি'),
  ('South Indian', 'South', 'সাউথ'),
  ('IMDb Top', 'IMDb Top 250', 'IMDb টপ ২৫০'),
  ('Dual Audio', 'Dual Audio', 'ডুয়াল অডিও'),
  ('Korean', 'Korean', 'কোরিয়ান'),
  ('Animation', 'Animation', 'অ্যানিমেশন'),
  ('Anime', 'Anime', 'অ্যানিমে'),
  ('Documentary', 'Documentary', 'ডকুমেন্টারি'),
  ('Foreign', 'World', 'বিশ্ব'),
];

/// All titles in one category (and year), newest first.
List<Title> byCategory(List<Title> catalog, String cat, {String? type, int? year, bool older = false}) {
  bool inCat(Title t) => cat == 'all' || t.categories.contains(cat) || (cat == 'Dual Audio' && t.tags.contains('Dual Audio'));
  return catalog.where((t) {
    if (type != null && t.type != type) return false;
    if (!inCat(t)) return false;
    if (year != null) return older ? (t.year != null && t.year! < year) : t.year == year;
    return true;
  }).toList()
    ..sort((a, b) => freshness(b).compareTo(freshness(a)));
}
