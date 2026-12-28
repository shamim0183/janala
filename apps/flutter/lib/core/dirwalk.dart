/// Directory-style servers: h5ai (DhakaFlix, Discovery) and plain "Index of /" listings
/// (port of connectors/dirwalk.ts, h5ai.ts, autoindex.ts). Walks category → year/letter folders →
/// title folders, newest folders first, and never opens a title folder during a scan.
library;

import 'dart:convert';

import 'html.dart';
import 'http.dart';
import 'net.dart';
import 'parse.dart';
import 'types.dart';

typedef Lister = Future<List<DirEntry>> Function(Ctx ctx, String dirUrl);

String fileFormat(String url) {
  if (RegExp(r'\.m3u8(\?|$)|/index\.m3u8', caseSensitive: false).hasMatch(url)) return 'hls';
  if (RegExp(r'\.mpd(\?|$)', caseSensitive: false).hasMatch(url)) return 'dash';
  return 'file';
}

// ── h5ai ─────────────────────────────────────────────────────────────────────

/// h5ai's JSON API: one POST per folder returns its children with modification times.
Future<List<DirEntry>> h5aiList(Ctx ctx, String dirUrl) async {
  var u = Uri.parse(dirUrl);
  if (!u.path.endsWith('/')) u = u.replace(path: '${u.path}/');
  final dirPath = u.path;
  final org = '${u.scheme}://${u.authority}';
  try {
    final res = await ctx.http(HttpReq(
      '$org$dirPath?',
      method: 'POST',
      headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({
        'action': 'get',
        'items': {'href': dirPath, 'what': 1},
      }),
      timeout: const Duration(seconds: 20),
    ));
    final data = safeJson(res.text);
    final items = data is Map ? data['items'] : null;
    if (items is! List) throw const FormatException('no items');
    return h5aiChildren(items, dirPath, org);
  } catch (_) {
    return htmlList(ctx, u.toString());
  }
}

List<DirEntry> h5aiChildren(List items, String dirPath, String originUrl) {
  final out = <DirEntry>[];
  // compare decoded paths: servers differ in how they encode "&", "(", "'" …
  final dir = decodeName(dirPath);
  for (final it in items) {
    if (it is! Map || it['href'] is! String) continue;
    final raw = it['href'] as String;
    final href = decodeName(raw);
    if (href == dir || !href.startsWith(dir)) continue;
    final rest = href.substring(dir.length);
    final isDir = rest.endsWith('/');
    final seg = isDir ? rest.substring(0, rest.length - 1) : rest;
    if (seg.isEmpty || seg.contains('/')) continue; // only direct children
    out.add(DirEntry(
      name: seg,
      url: originUrl + (RegExp(r'%[0-9a-f]{2}', caseSensitive: false).hasMatch(raw) ? raw : encodeUri(raw)),
      isDir: isDir,
      size: (it['size'] as num?)?.toInt(),
      mtime: (it['time'] as num?)?.toInt(),
    ));
  }
  return out;
}

/// Fallback: links of an HTML listing that are direct children of the folder.
Future<List<DirEntry>> htmlList(Ctx ctx, String dirUrl) async {
  final res = await getText(ctx, dirUrl);
  return _children(res.text, res.url.isNotEmpty ? res.url : dirUrl, withMeta: false);
}

// ── Apache / nginx "Index of /" ───────────────────────────────────────────────

const _months = {'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, 'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12};

int? parseListingDate(String text) {
  var m = RegExp(r'(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})').firstMatch(text);
  if (m != null) return DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!)).millisecondsSinceEpoch;
  m = RegExp(r'(\d{1,2})-([A-Za-z]{3})-(\d{4}) (\d{2}):(\d{2})').firstMatch(text);
  if (m != null && _months[m[2]!.toLowerCase()] != null) {
    return DateTime.utc(int.parse(m[3]!), _months[m[2]!.toLowerCase()]!, int.parse(m[1]!), int.parse(m[4]!), int.parse(m[5]!)).millisecondsSinceEpoch;
  }
  m = RegExp(r'(\d{4})-([A-Za-z]{3})-(\d{1,2}) (\d{2}):(\d{2})').firstMatch(text);
  if (m != null && _months[m[2]!.toLowerCase()] != null) {
    return DateTime.utc(int.parse(m[1]!), _months[m[2]!.toLowerCase()]!, int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!)).millisecondsSinceEpoch;
  }
  return null;
}

int? parseSize(String text) {
  final m = RegExp(r'(?:^|\s)(\d+(?:\.\d+)?)\s*([KMGT])i?B?(?:\s|$)', caseSensitive: false).firstMatch(text) ?? RegExp(r'(?:^|\s)(\d{4,})(?:\s|$)').firstMatch(text);
  if (m == null) return null;
  final n = double.parse(m[1]!);
  final unit = (m.groupCount >= 2 ? m[2] ?? '' : '').toUpperCase();
  const k = 1024;
  final mul = switch (unit) { 'K' => k, 'M' => k * k, 'G' => k * k * k, 'T' => k * k * k * k, _ => 1 };
  return (n * mul).round();
}

List<DirEntry> parseAutoindex(String html, String pageUrl) => _children(html, pageUrl, withMeta: true);

List<DirEntry> _children(String html, String pageUrl, {required bool withMeta}) {
  final base = Uri.parse(pageUrl);
  final dirPath = base.path.endsWith('/') ? base.path : '${base.path}/';
  final out = <DirEntry>[];
  final seen = <String>{};
  for (final a in anchors(html, base.toString())) {
    final u = Uri.parse(a.href);
    if (u.scheme != base.scheme || u.authority != base.authority || u.query.isNotEmpty || !u.path.startsWith(dirPath)) continue;
    final rest = u.path.substring(dirPath.length);
    final isDir = rest.endsWith('/');
    final seg = isDir ? rest.substring(0, rest.length - 1) : rest;
    if (seg.isEmpty || seg.contains('/') || seg.startsWith('_h5ai') || seen.contains(seg)) continue;
    seen.add(seg);
    int? mtime, size;
    if (withMeta) {
      // the date/size follow the link on the same line (pre) or in the same table row
      final tail = html.substring(a.end, (a.end + 400).clamp(0, html.length)).split(RegExp(r'\n|</tr>', caseSensitive: false)).first.replaceAll(RegExp(r'<[^>]+>'), ' ');
      mtime = parseListingDate(tail);
      size = isDir ? null : parseSize(tail);
    }
    out.add(DirEntry(name: decodeName(seg), url: u.toString(), isDir: isDir, mtime: mtime, size: size));
  }
  return out;
}

Future<List<DirEntry>> autoindexList(Ctx ctx, String dirUrl) async {
  final url = dirUrl.endsWith('/') ? dirUrl : '$dirUrl/';
  final res = await getText(ctx, url);
  return parseAutoindex(res.text, res.url.isNotEmpty ? res.url : url);
}

Lister listerFor(String kind) => kind == 'h5ai' ? h5aiList : autoindexList;

// ── the crawler ─────────────────────────────────────────────────────────────

const _posterNames = ['a_AL_.jpg', 'poster.jpg', 'folder.jpg', 'cover.jpg'];

/// Category folders ("English Movies (1080p)") have no year; title folders almost always carry one
/// ("Jailer 2 (2026)"). Year-less titles are still found: we descend into them and group their files.
bool _isTitleFolder(String name) => !isGroupingFolder(name) && RegExp(r'(?:^|[^0-9])(19|20)\d{2}(?:[^0-9]|$)').hasMatch(name);

class _Job {
  final String url;
  final int depth;
  final List<String> trail;
  const _Job(this.url, this.depth, this.trail);
}

class ScanProgress {
  final int done, queued, items;
  const ScanProgress(this.done, this.queued, this.items);
}

Stream<RawItem> walkDirectory(
  Ctx ctx,
  ServerEntry server, {
  int maxDepth = 5,
  int maxItems = 50000,
  int concurrency = 4,
  bool Function()? cancelled,
  void Function(ScanProgress p)? onProgress,
}) async* {
  final list = listerFor(server.kind);
  final roots = server.roots.isNotEmpty ? server.roots.map((r) => resolveUrl(server.url, encodeUri(r))).toList() : [server.url];
  var queue = roots.map((u) => _Job(u, 0, [baseName(u)])).toList();
  final seen = <String>{};
  var emitted = 0, done = 0;
  final buffer = <RawItem>[];

  while (queue.isNotEmpty && emitted < maxItems && !(cancelled?.call() ?? false)) {
    final batch = queue;
    queue = [];
    await pool<_Job>(batch, concurrency, (job, _) async {
      if (!seen.add(job.url)) return;
      final entries = await list(ctx, job.url);
      done++;
      final trailText = job.trail.join(' / ');
      final seriesContext = looksLikeSeriesContainer(trailText);
      // newest first so "Just added" fills up quickly
      entries.sort((a, b) => (b.mtime ?? 0).compareTo(a.mtime ?? 0));

      final loose = <String, (RawItem, List<MediaFile>)>{};
      for (final e in entries) {
        if (e.isDir) {
          if (isJunkFolder(e.name)) continue;
          if (job.depth < maxDepth && !_isTitleFolder(e.name)) {
            queue.add(_Job(e.url, job.depth + 1, [...job.trail, e.name]));
            continue;
          }
          final p = parseName(e.name);
          buffer.add(RawItem(
            serverId: server.id,
            ref: e.url,
            title: p.title,
            year: p.year,
            type: p.isSeries || seriesContext ? 'series' : 'movie',
            categories: categorize([trailText, e.name]),
            addedAt: e.mtime,
            quality: p.quality,
            tags: p.tags,
            posterCandidates: _posterNames.map((n) => resolveUrl(e.url.endsWith('/') ? e.url : '${e.url}/', n)).toList(),
          ));
        } else if (videoExt.hasMatch(e.name)) {
          final p = parseName(e.name);
          final file = MediaFile(url: e.url, name: e.name, size: e.size, quality: p.quality, format: fileFormat(e.url));
          if (p.episode != null || seriesContext) {
            final k = p.title.toLowerCase();
            final g = loose[k];
            if (g != null) {
              g.$2.add(file);
            } else {
              loose[k] = (
                RawItem(
                  serverId: server.id,
                  ref: '${job.url}#${Uri.encodeComponent(p.title)}',
                  title: p.title,
                  year: p.year,
                  type: 'series',
                  categories: categorize([trailText, e.name]),
                  addedAt: e.mtime,
                  quality: p.quality,
                  tags: p.tags,
                ),
                [file]
              );
            }
          } else {
            buffer.add(RawItem(
              serverId: server.id,
              ref: e.url,
              title: p.title,
              year: p.year,
              type: 'movie',
              categories: categorize([trailText, e.name]),
              addedAt: e.mtime,
              quality: p.quality,
              tags: p.tags,
              files: [file],
            ));
          }
        }
      }
      for (final g in loose.values) {
        buffer.add(g.$1..files = g.$2);
      }
      onProgress?.call(ScanProgress(done, queue.length, emitted + buffer.length));
    }, cancelled: cancelled);
    while (buffer.isNotEmpty && emitted < maxItems) {
      emitted++;
      yield buffer.removeAt(0);
    }
  }
}

// ── opening a title ─────────────────────────────────────────────────────────

final _subExt = RegExp(r'\.(srt|vtt|ass|ssa)$', caseSensitive: false);
final _subLangs = <(RegExp, String)>[
  (RegExp(r'\b(eng?|english)\b', caseSensitive: false), 'English'),
  (RegExp(r'\b(ben|bn|bangla|bengali)\b', caseSensitive: false), 'বাংলা'),
  (RegExp(r'\b(hin?|hindi)\b', caseSensitive: false), 'Hindi'),
  (RegExp(r'\b(ara?|arabic)\b', caseSensitive: false), 'Arabic'),
  (RegExp(r'\b(spa|es|spanish)\b', caseSensitive: false), 'Spanish'),
];

/// Attach .srt/.vtt files that sit next to the videos (matched by name, or all if one video).
void attachSubs(List<MediaFile> videos, List<DirEntry> entries) {
  final subs = entries.where((e) => !e.isDir && _subExt.hasMatch(e.name)).toList();
  if (subs.isEmpty) return;
  String stem(String n) => n.replaceAll(RegExp(r'\.[^.]+$'), '').toLowerCase();
  for (final v in videos) {
    final vs = stem(v.name);
    final mine = subs.where((s) => stem(s.name).startsWith(vs) || videos.length == 1).toList();
    if (mine.isEmpty) continue;
    v.subs = mine.map((s) {
      final st = stem(s.name);
      final rest = st.startsWith(vs) ? st.substring(vs.length) : st;
      String? lang;
      for (final (re, l) in _subLangs) {
        if (re.hasMatch(rest.isEmpty ? s.name : rest)) {
          lang = l;
          break;
        }
      }
      final fallback = decodeName(s.name).replaceAll(_subExt, '');
      return Sub(s.url, lang ?? (fallback.isEmpty ? 'Subtitle' : (fallback.length > 24 ? fallback.substring(fallback.length - 24) : fallback)));
    }).toList();
  }
}

/// Open a title folder: files, seasons/episodes and a poster.
Future<Resolved> resolveDirectoryItem(Ctx ctx, ServerEntry server, RawItem item) async {
  if (item.files?.isNotEmpty == true) {
    if (item.type != 'series') return Resolved(files: item.files!);
    // loose episode files grouped during the scan
    final eps = <Episode>[];
    for (final f in item.files!) {
      final p = parseName(f.name);
      eps.add(Episode(season: p.season ?? 1, episode: p.episode ?? eps.length + 1, title: p.title, files: [f]));
    }
    eps.sort((a, b) => a.season != b.season ? a.season - b.season : a.episode - b.episode);
    return Resolved(episodes: eps);
  }
  final list = listerFor(server.kind);
  final folder = item.ref.split('#').first;
  final entries = await list(ctx, folder);
  final files = <MediaFile>[];
  String? poster;
  final seasonDirs = <DirEntry>[];
  for (final e in entries) {
    if (e.isDir) {
      if (RegExp(r'season|^s\d{1,2}$|\bS\d{1,2}\b|part|volume', caseSensitive: false).hasMatch(e.name) || item.type == 'series') seasonDirs.add(e);
    } else if (videoExt.hasMatch(e.name)) {
      files.add(MediaFile(url: e.url, name: e.name, size: e.size, quality: parseName(e.name).quality, format: fileFormat(e.url)));
    } else if (imageExt.hasMatch(e.name)) {
      final n = e.name.toLowerCase();
      if (poster == null || RegExp('a_al_|poster|folder|cover').hasMatch(n)) poster = e.url;
    }
  }

  final episodes = <Episode>[];
  var partial = false;
  void addEp(MediaFile f, int fallbackSeason) {
    final p = parseName(f.name);
    episodes.add(Episode(season: p.season ?? fallbackSeason, episode: p.episode ?? episodes.length + 1, title: p.title, files: [f]));
  }

  if (item.type == 'series') {
    for (final f in files) {
      addEp(f, 1);
    }
    for (final d in seasonDirs) {
      final sNum = parseName(d.name).season ?? int.tryParse(RegExp(r'\d+').firstMatch(d.name)?[0] ?? '') ?? 1;
      try {
        final sub = await list(ctx, d.url);
        final added = <MediaFile>[];
        for (final e in sub) {
          if (!e.isDir && videoExt.hasMatch(e.name)) {
            final f = MediaFile(url: e.url, name: e.name, size: e.size, format: fileFormat(e.url));
            added.add(f);
            addEp(f, sNum);
          }
        }
        attachSubs(added, sub);
      } catch (_) {
        partial = true; // skip a broken season
      }
    }
    episodes.sort((a, b) => a.season != b.season ? a.season - b.season : a.episode - b.episode);
  }
  attachSubs(files, entries);
  files.sort((a, b) => (b.size ?? 0).compareTo(a.size ?? 0));
  return Resolved(files: item.type == 'series' ? const [] : files, episodes: episodes.isEmpty ? null : episodes, poster: poster, partial: partial);
}
