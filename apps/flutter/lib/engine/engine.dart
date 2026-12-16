/// The brain of the app (port of apps/web/src/lib/engine.ts):
///  1. show what was saved last time at once (titles, posters, live channels)
///  2. get the community server list (a free static file, at most twice a day)
///  3. which servers work on THIS internet? Each ISP the phone has been on is remembered —
///     home, office, a friend's house: checked once, never again (and no Cloudflare request)
///  4. scan the working servers for new titles (local network only), save them on the phone
///  5. fetch posters / story for what's on screen (Cinemeta)
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/catalog.dart';
import '../core/coalesce.dart';
import '../core/connectors.dart';
import '../core/detect.dart';
import '../core/http.dart';
import '../core/net.dart';
import '../core/search.dart' as s;
import '../core/types.dart';
import 'meta.dart';
import 'store.dart';

String directoryUrl = 'https://janala-directory.janala-bd.workers.dev';

/// official builds carry a key (CI: a one-way hash of a GitHub secret); copies built from GitHub have none
const kAppKey = String.fromEnvironment('APP_KEY');

/// a directory address with the app key attached
Uri dirUri(String path) => Uri.parse('$directoryUrl$path${kAppKey.isEmpty ? '' : '${path.contains('?') ? '&' : '?'}k=${Uri.encodeComponent(kAppKey)}'}');
String catalogUrl = 'https://janala-catalog.janala-bd.workers.dev';

class EngineStatus {
  /// idle | checking (servers) | scanning (titles)
  final String phase;
  final int done, total, titles;
  const EngineStatus(this.phase, {this.done = 0, this.total = 0, this.titles = 0});
  bool get busy => phase != 'idle';
}

class Engine {
  /// Android TV box or projector (set by the app at start): gentler background work, titles re-read once a day
  static bool tv = false;
  /// Low-RAM Android device (<= 2.5 GB RAM, e.g. 2 GB Android 13 projectors / TV boxes / budget phones)
  static bool lowRam = false;
  static bool get constrained => tv || lowRam;
  static const _ctx = Ctx();
  static late SharedPreferences prefs;

  static final servers = ValueNotifier<List<ServerEntry>>([]);
  static final catalog = ValueNotifier<List<Title>>([]);
  static final channels = ValueNotifier<List<Channel>>([]);
  static final status = ValueNotifier<EngineStatus>(const EngineStatus('idle'));
  static final isp = ValueNotifier<String?>(null);

  /// bumped when a poster/story arrives or progress/lists change (rows re-read)
  static final changed = ValueNotifier<int>(0);

  /// one-shot "scan finished" signal for the little done card
  static final scanDone = ValueNotifier<int>(0);

  static final _items = <String, List<RawItem>>{};
  static final _metas = <String, Meta?>{};
  static Timer? _metaSaveT;

  static Future<void> init() async {
    // web preview / automated checks only: ?dir=http://127.0.0.1:19087 points at local test servers
    if (kIsWeb) {
      final d = Uri.base.queryParameters['dir'];
      if (d != null) {
        directoryUrl = d;
        catalogUrl = d;
        cinemeta = d;
        NetPolicy.allowLoopback = true;
      }
    }
    prefs = await SharedPreferences.getInstance();
    try {
      await Store.init();
    } catch (_) {}
    try {
      final sv = await Store.read('servers');
      if (sv is List) {
        final list = <ServerEntry>[];
        for (final m in sv.whereType<Map>()) {
          try {
            list.add(ServerEntry.fromJson(Map<String, dynamic>.from(m)));
          } catch (_) {}
        }
        servers.value = list;
      }
    } catch (_) {}
    // saved titles, posters & channels: read + parsed in ONE background isolate so the last catalog
    // shows on launch without freezing 2 GB phones (fresh scans then run in the background)
    var loaded = const <String, Object?>{};
    try {
      loaded = await Store.readMany(
        ['metas', 'channels', for (final sv in servers.value) 'items-${sv.id}'],
        tv ? _parseStoredTv : _parseStored,
      );
    } catch (_) {}
    for (final sv in servers.value) {
      final items = loaded['items-${sv.id}'];
      if (items is List<RawItem>) _items[sv.id] = items;
    }
    final m = loaded['metas'];
    if (m is Map<String, Meta?>) _metas.addAll(m);
    final ch = loaded['channels'];
    if (ch is List<Channel>) channels.value = ch;
    _asn = prefs.getInt('asn') ?? 0;
    isp.value = prefs.getString('isp');
    _rebuild();
  }

  // ── catalog ───────────────────────────────────────────────────────────────

  static Map<String, Title> _byKey = const {};
  static int _rebuildSeq = 0;

  static void _applyCatalog(List<Title> built) {
    _byKey = {for (final t in built) t.key: t};
    catalog.value = built;
  }

  static void _rebuild() {
    unawaited(_rebuildAsync());
  }

  /// merges every server's titles; completes once the new catalog is on screen
  static Future<void> _rebuildAsync() async {
    final ok = {for (final sv in servers.value) if (sv.enabled && sv.reachable != false) sv.id};
    final all = <RawItem>[];
    for (final e in _items.entries) {
      if (ok.contains(e.key)) all.addAll(e.value);
    }
    _lastMergeSize = all.length;
    final metaCopy = <String, Meta>{for (final e in _metas.entries) if (e.value != null) e.key: e.value!};
    final seq = ++_rebuildSeq;
    // Offload large catalog merges/sorts to a background Dart Isolate so 2 GB RAM Android TVs never stutter.
    if (!kIsWeb && all.length > 500) {
      List<Title> built;
      try {
        built = await compute(_buildCatalogIsolate, (all, metaCopy));
      } catch (_) {
        built = buildCatalog(all, metaCopy);
      }
      if (seq == _rebuildSeq) _applyCatalog(built);
      return;
    }
    _applyCatalog(buildCatalog(all, metaCopy));
  }

  static int _lastMergeSize = 0;

  /// Scans call this for every title found: the screen is updated at most every ~0.45 s (phones/PC)
  /// or ~1.2 s (TVs / 2 GB RAM), a bit slower as the catalog grows, and never two merges at once.
  static final _rebuilder = Coalescer(
    _rebuildAsync,
    gap: () => Duration(milliseconds: ((constrained ? 1200 : 450) + _lastMergeSize ~/ 25).clamp(0, 5000)),
  );

  static void _rebuildSoon() => _rebuilder.poke();

  static Title? byKey(String key) => _byKey[key];
  /// title search; a category word ("Bangla", "হিন্দি", "Anime") shows that whole category
  static List<Title> find(String q) {
    final w = q.trim().toLowerCase();
    for (final (id, en, bn) in browseCats) {
      if (id != 'all' && (w == en.toLowerCase() || w == bn || w == id.toLowerCase())) return byCategory(catalog.value, id);
    }
    return s.search(catalog.value, q);
  }

  /// Off-main-thread search via background Isolate on large libraries (instant fallback for small lists).
  static Future<List<Title>> findAsync(String q) async {
    final list = catalog.value;
    if (q.trim().isEmpty) return const [];
    if (kIsWeb || list.length <= 1500) return find(q);
    try {
      return await compute(_findCatalogIsolate, (list, q));
    } catch (_) {
      return find(q);
    }
  }
  static ServerEntry? server(String id) => servers.value.where((x) => x.id == id).firstOrNull;

  // ── start-up ──────────────────────────────────────────────────────────────

  static bool _running = false;
  static bool _playbackActive = false;

  /// Pause background catalog scanning and metadata fetching while a video is actively playing
  /// so TVs, 2 GB RAM projectors, and phones dedicate 100% of CPU & Wi-Fi bandwidth to smooth playback.
  static void setPlaybackActive(bool active) {
    _playbackActive = active;
    if (active) {
      _cancel = true;
    } else {
      _pumpMeta();
    }
  }

  /// true while an automatic re-check runs (6-hourly / resumed) — the status strip explains it
  static final autoRecheck = ValueNotifier<bool>(false);

  /// non-null when the user switched to a new unseen ISP whose old servers don't respond:
  /// UI shows a popup asking the user to tap Refresh instead of auto-scanning on startup.
  static final ispChangePrompt = ValueNotifier<String?>(null);

  static void dismissIspPrompt() => ispChangePrompt.value = null;

  static Future<void> confirmIspRefresh() async {
    ispChangePrompt.value = null;
    await start(force: true);
  }

  /// Called once when the app opens (and by "Check again").
  static Future<void> start({bool force = false}) async {
    if (_running) return;
    _running = true;
    try {
      await _fetchServerList(force: force);
      if (force) {
        ispChangePrompt.value = null;
        await _checkAll();
      } else if (!await _sameNetwork()) {
        final prompted = await _networkChanged();
        if (prompted) return;
      } else {
        // same network as last time: only servers added since then are checked
        await _check(servers.value.where((x) => x.reachable == null && x.enabled).toList());
        // websites on the open internet answer everywhere and can fool that quick test: confirm the
        // ISP (one tiny request, no database) and switch to the right list if it changed
        if (await _confirmIsp()) return;
      }
      // Load Live TV immediately so channels appear right away instead of waiting minutes
      // behind ~1000 BDIX probes and full movie server scans.
      final needLiveNow = force ||
          channels.value.isEmpty ||
          servers.value.any((x) => x.isLive && x.enabled && x.reachable == true && (x.lastScan ?? 0) == 0);
      if (needLiveNow) {
        await _loadChannels(probeIfEmpty: force || channels.value.isEmpty);
      }
      // first launch / nothing saved yet: read the servers that already answered FIRST, so movies show
      // in seconds instead of after trying ~1000 built-in addresses (those are scanned right after)
      var scannedEarly = false;
      if (!_playbackActive && catalog.value.isEmpty && _items.values.every((l) => l.isEmpty)) {
        await _scanStale(force: force);
        scannedEarly = true;
      }
      // the ~1000 known BDIX servers built into the app: on a first install (and on any network
      // where nothing answers yet) the phone tries them all once and keeps what works
      final key = 'known-done:$_asn';
      if (!(prefs.getBool(key) ?? false) || (force && !servers.value.any((x) => x.reachable == true))) {
        await _discoverKnown();
        await prefs.setBool(key, true);
        if (channels.value.isEmpty ||
            servers.value.any((x) => x.isLive && x.enabled && x.reachable == true && (x.lastScan ?? 0) == 0)) {
          await _loadChannels(probeIfEmpty: channels.value.isEmpty);
        }
      }
      if (!_playbackActive) {
        // after an early scan only newly found (never tried) servers are left to read
        await _scanStale(force: force && !scannedEarly);
      }
    } finally {
      _running = false;
      autoRecheck.value = false;
      status.value = const EngineStatus('idle');
    }
  }

  /// the community list, at most every 12 hours (a free static file first, the worker only if that fails)
  static Future<void> _fetchServerList({bool force = false}) async {
    final last = prefs.getInt('servers-at') ?? 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isTrusted = prefs.getBool('dev-trusted') ?? false;
    final refreshGap = isTrusted ? 12 * 3600 * 1000 : 24 * 3600 * 1000;
    if (!force && servers.value.isNotEmpty && nowMs - last < refreshGap) return;
    List? rows;
    var snapAt = 0;
    try {
      final r = await http.get(Uri.parse('$catalogUrl/v1/servers.json')).timeout(const Duration(seconds: 10));
      if (r.statusCode == 200) {
        final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
        rows = j['rows'] as List?;
        snapAt = ((j['updatedAt'] ?? j['at']) as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    if (rows != null && rows.isNotEmpty && snapAt > 0) {
      final lastDelta = prefs.getInt('servers-delta-at') ?? 0;
      if (force || nowMs - lastDelta > 6 * 3600 * 1000) {
        try {
          final r = await http.get(dirUri('/v1/servers?since=$snapAt')).timeout(const Duration(seconds: 8));
          if (r.statusCode == 200) {
            final extra = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['servers'] as List? ?? const [];
            if (extra.isNotEmpty) rows = [...extra, ...rows];
            await prefs.setInt('servers-delta-at', nowMs);
          }
        } catch (_) {}
      }
    }
    if (rows == null || rows.isEmpty) {
      try {
        final r = await http.get(dirUri('/v1/servers')).timeout(const Duration(seconds: 10));
        if (r.statusCode == 200) rows = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['servers'] as List?;
      } catch (_) {}
    }
    // Cloudflare unreachable / over its daily limit, and nothing saved yet (first install): the list
    // built into the app (refreshed on every build), so a new phone still finds servers
    var bundled = false;
    if ((rows == null || rows.isEmpty) && servers.value.isEmpty) {
      try {
        rows = (jsonDecode(await rootBundle.loadString('assets/servers.json')) as Map)['rows'] as List?;
        bundled = true;
      } catch (_) {}
    }
    if (rows == null || rows.isEmpty) return;
    // owner's trusted devices always get fresh + review servers; others only re-check trust once a week
    final dev = prefs.getString('dev-id') ?? '';
    final trustAt = prefs.getInt('dev-trusted-at') ?? 0;
    final checkMine = !bundled && dev.length >= 12 && (isTrusted || force || trustAt == 0 || nowMs - trustAt > 7 * 86400 * 1000);
    if (checkMine) {
      try {
        final r = await http.get(dirUri('/v1/servers/mine?dev=$dev')).timeout(const Duration(seconds: 8));
        if (r.statusCode == 200) {
          final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
          await prefs.setBool('dev-trusted', j['trusted'] == true);
          await prefs.setInt('dev-trusted-at', nowMs);
          final mineList = j['servers'] as List? ?? const [];
          if (mineList.isNotEmpty) rows = [...mineList, ...rows];
        }
      } catch (_) {}
    }
    final mine = {for (final sv in servers.value) sv.id: sv};
    final merged = <ServerEntry>[];
    for (final r in rows!.whereType<Map>()) {
      final kind = '${r['kind']}';
      if (!supportedKinds.contains(kind)) continue;
      final id = '${r['id']}';
      final old = mine.remove(id);
      merged.add(old ??
          ServerEntry(
            id: id,
            url: '${r['url']}',
            kind: kind,
            name: '${r['name'] ?? r['url']}',
            roots: (r['roots'] as List?)?.map((e) => '$e').toList(),
          ));
    }
    // servers the user added by hand stay
    merged.addAll(mine.values.where((x) => x.source == 'user'));
    servers.value = merged;
    // a built-in list counts as old: the real one is fetched as soon as Cloudflare answers again
    if (!bundled) await prefs.setInt('servers-at', DateTime.now().millisecondsSinceEpoch);
    await _saveServers();
  }

  /// try every built-in address (16 at a time, 3 s each), recognise what answers, add it
  static Future<void> _discoverKnown() async {
    List known;
    try {
      known = jsonDecode(await rootBundle.loadString('assets/known-servers.json')) as List;
    } catch (_) {
      return;
    }
    final have = {for (final sv in servers.value) sv.id};
    final todo = <(String, String)>[];
    final pos = <int>[]; // where each one sits in the built-in list (for resuming)
    // a round cut short (app closed) carries on where it stopped instead of starting over
    final cursorKey = 'known-cursor:$_asn';
    final from = prefs.getInt(cursorKey) ?? 0;
    if (from > 0) autoRecheck.value = true;
    final list = known.whereType<Map>().toList();
    for (var i = from; i < list.length; i++) {
      final k = list[i];
      final u = '${k['u'] ?? ''}';
      if (u.isEmpty) continue;
      try {
        if (have.contains(serverIdFor(u))) continue;
      } catch (_) {
        continue;
      }
      todo.add((u, '${k['n'] ?? ''}'));
      pos.add(i);
    }
    if (todo.isEmpty) {
      await prefs.remove(cursorKey);
      return;
    }
    var done = 0;
    final found = <ServerEntry>[];
    status.value = EngineStatus('checking', total: todo.length);
    // in chunks of 100, saving how far it got after each
    for (var c = 0; c < todo.length; c += 100) {
    final chunk = todo.sublist(c, c + 100 > todo.length ? todo.length : c + 100);
    await pool<(String, String)>(chunk, 16, (k, _) async {
      final r = await probe(_ctx, k.$1, timeout: const Duration(seconds: 3));
      if (r.ok) {
        final sv = await detectServer(_ctx, k.$1, name: k.$2);
        if (sv != null && supportedKinds.contains(sv.kind) && !found.any((x) => x.id == sv.id) && !have.contains(sv.id)) {
          sv.reachable = true;
          sv.latencyMs = r.ms;
          found.add(sv);
        }
      }
      status.value = EngineStatus('checking', done: ++done, total: todo.length);
    });
    if (found.isNotEmpty) {
      servers.value = [...servers.value.where((x) => !found.any((f) => f.id == x.id)), ...found];
      await _saveServers();
    }
    await prefs.setInt(cursorKey, pos[chunk.length + c - 1] + 1);
    }
    await prefs.remove(cursorKey);
    if (found.isEmpty) return;
    _rememberIsp();
    _rebuild();
  }

  static Future<void> _saveServers() => Store.write('servers', servers.value.map((x) => x.toJson()).toList());

  static String _probeUrl(ServerEntry s) => s.roots.isNotEmpty ? resolveUrl(s.url, encodeUri(s.roots.first)) : s.url;

  /// check servers 6 at a time (never all at once: phones on weak Wi-Fi choke)
  static Future<void> _check(List<ServerEntry> list) async {
    if (list.isEmpty) return;
    var done = 0;
    status.value = EngineStatus('checking', total: list.length);
    await pool<ServerEntry>(list, 6, (sv, _) async {
      final r = await probe(_ctx, _probeUrl(sv), timeout: Duration(seconds: sv.isLive ? 7 : 4));
      sv.reachable = r.ok;
      sv.latencyMs = r.ok ? r.ms : null;
      done++;
      status.value = EngineStatus('checking', done: done, total: list.length);
    });
    servers.value = [...servers.value];
    await _saveServers();
    _rememberIsp();
    _rebuild();
  }

  static Future<void> _checkAll() => _check(servers.value.where((x) => x.enabled).toList());

  // ── each ISP remembered ───────────────────────────────────────────────────

  static int _asn = 0;

  static Map<String, dynamic> _profiles() {
    try {
      return Map<String, dynamic>.from(jsonDecode(prefs.getString('isp-profiles') ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  static void _rememberIsp() {
    if (_asn == 0) return;
    final reach = <String, int>{};
    for (final sv in servers.value) {
      if (sv.reachable != null) reach[sv.id] = sv.reachable! ? (sv.latencyMs ?? 999) : -1;
    }
    final all = _profiles();
    all['$_asn'] = {'isp': isp.value, 'at': DateTime.now().millisecondsSinceEpoch, 'reach': reach};
    // keep the 20 most recent networks
    final keep = all.entries.toList()..sort((a, b) => ((b.value as Map)['at'] as num).compareTo((a.value as Map)['at'] as num));
    prefs.setString('isp-profiles', jsonEncode(Map.fromEntries(keep.take(20))));
  }

  /// do the two fastest working servers still answer? (no Cloudflare request)
  static Future<bool> _sameNetwork() async {
    // live-TV lists on the open internet answer on every network: they can't tell networks apart
    final known = servers.value.where((x) => x.enabled && x.reachable == true && !x.isLive).toList()..sort((a, b) => (a.latencyMs ?? 1 << 30).compareTo(b.latencyMs ?? 1 << 30));
    if (known.isEmpty) return false;
    final ok = await Future.wait(known.take(2).map((x) => probe(_ctx, _probeUrl(x), timeout: const Duration(seconds: 4)).then((r) => r.ok)));
    return ok.any((x) => x);
  }

  static Future<bool> _confirmIsp() async {
    if (_asn == 0) return false;
    try {
      final r = await http.get(dirUri('/v1/whoami')).timeout(const Duration(seconds: 6));
      if (r.statusCode != 200) return false;
      final asn = ((jsonDecode(r.body) as Map)['asn'] as num?)?.toInt() ?? 0;
      if (asn != 0 && asn != _asn) return await _networkChanged();
    } catch (_) {}
    return false;
  }

  /// A different network: ask once which ISP this is. Known → its saved list (no checks).
  /// New ISP for an existing user → show Refresh popup instead of auto-scanning.
  /// Brand-new install → check every server once and remember it.
  /// Returns true if the ISP-change prompt was shown (caller should pause auto-scanning).
  static Future<bool> _networkChanged() async {
    final prevAsn = _asn;
    _asn = 0; // nothing is saved under the old ISP until we know this one
    await prefs.remove('asn');
    try {
      final r = await http.get(dirUri('/v1/whoami')).timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) {
        final j = jsonDecode(r.body) as Map;
        _asn = (j['asn'] as num?)?.toInt() ?? 0;
        isp.value = j['isp'] as String?;
        await prefs.setInt('asn', _asn);
        if (isp.value != null) await prefs.setString('isp', isp.value!);
      }
    } catch (_) {}
    // Cloudflare didn't answer: assume the network we were on before (it usually is)
    if (_asn == 0 && prevAsn != 0) {
      _asn = prevAsn;
      await prefs.setInt('asn', _asn);
    }
    final profs = _profiles();
    final p = _asn != 0 ? profs['$_asn'] : null;
    if (p is Map && p['reach'] is Map) {
      final reach = p['reach'] as Map;
      for (final sv in servers.value) {
        final v = reach[sv.id];
        sv.reachable = v == null ? null : (v as num) >= 0;
        sv.latencyMs = v != null && (v as num) >= 0 ? v.toInt() : null;
      }
      servers.value = [...servers.value];
      _rebuild();
      // Saved ISP profile exists: trust it and only probe brand-new unknown servers
      // (full re-check only runs when the user explicitly taps Refresh / Check again).
      await _check(servers.value.where((x) => x.reachable == null && x.enabled).toList());
      return false;
    }
    final hasHistory =
        prevAsn != 0 ||
        profs.isNotEmpty ||
        servers.value.any((x) => x.reachable == true || (x.lastScan ?? 0) > 0);
    if (hasHistory) {
      // Existing user moved to a new ISP where previous servers don't respond: prompt to refresh
      ispChangePrompt.value = isp.value ?? '';
      return true;
    }
    await _checkAll();
    return false;
  }

  // ── scanning ──────────────────────────────────────────────────────────────

  static bool _cancel = false;
  static const _tvMaxPerServer = 1200;

  /// Live ISP probe for "Add a server" — reports exact HTTP status, latency, M3U channel count & sample channels,
  /// and warns if the link is only a single HLS stream (.m3u8) instead of a multi-channel playlist.
  static Future<ServerCheckResult> testServerUrl(String input, {required String Function(String en, String bn) t}) async {
    final text = input.trim();
    if (text.isEmpty) {
      return ServerCheckResult(ok: false, error: t('Type an address first', 'আগে একটা ঠিকানা বা M3U লিংক লিখুন'));
    }
    final targetUrl = text.contains('://') ? text : 'http://$text';
    final uri = Uri.tryParse(targetUrl);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return ServerCheckResult(ok: false, error: t('Invalid URL format', 'সঠিক লিংক দিন (যেমন http://... বা https://...)'));
    }
    final sw = Stopwatch()..start();
    try {
      final res = await http.get(uri, headers: const {'User-Agent': 'VLC/3.0.18'}).timeout(const Duration(seconds: 7));
      sw.stop();
      final ms = sw.elapsedMilliseconds;
      final code = res.statusCode;
      if (code < 200 || code >= 300) {
        return ServerCheckResult(
          ok: false,
          statusCode: code,
          latencyMs: ms,
          error: t(
            'Not working in your ISP (HTTP $code · $ms ms)',
            'আপনার ISP থেকে কাজ করছে না (HTTP $code · $ms ms)',
          ),
        );
      }
      final body = res.body;
      final head = body.length > 4000 ? body.substring(0, 4000) : body;
      final looksM3u = head.contains('#EXTM3U') || targetUrl.toLowerCase().contains('.m3u');
      if (looksM3u) {
        final isSingleHls = (head.contains('#EXT-X-TARGETDURATION') || head.contains('#EXT-X-STREAM-INF')) && !head.contains('tvg-');
        if (isSingleHls) {
          return ServerCheckResult(
            ok: false,
            statusCode: code,
            latencyMs: ms,
            kind: 'hls',
            isSingleStream: true,
            error: t(
              'HTTP 200 ($ms ms), but this is a single channel stream (.m3u8), not a multi-channel TV playlist.',
              'HTTP 200 পাওয়া গেছে ($ms ms), কিন্তু এটা শুধু ১টা সিঙ্গেল চ্যানেল স্ট্রিম (.m3u8) — পুরো প্লেলিস্ট না!',
            ),
          );
        }
        final names = <String>[];
        for (final line in body.split('\n')) {
          final l = line.trim();
          if (l.startsWith('#EXTINF')) {
            final comma = l.lastIndexOf(',');
            if (comma >= 0 && comma + 1 < l.length) {
              final nm = l.substring(comma + 1).trim();
              if (nm.isNotEmpty) names.add(nm);
            }
          }
        }
        if (names.isEmpty) {
          return ServerCheckResult(
            ok: false,
            statusCode: code,
            latencyMs: ms,
            kind: 'm3u',
            error: t(
              'HTTP 200 ($ms ms), but 0 TV channels were found inside this M3U file.',
              'HTTP 200 পাওয়া গেছে ($ms ms), কিন্তু এই M3U ফাইলের ভেতর কোনো টিভি চ্যানেল পাওয়া যায়নি।',
            ),
          );
        }
        return ServerCheckResult(
          ok: true,
          statusCode: code,
          latencyMs: ms,
          kind: 'm3u',
          channelCount: names.length,
          sampleChannels: names.take(5).toList(),
        );
      }
      final sv = await detectServer(_ctx, targetUrl);
      if (sv == null || !supportedKinds.contains(sv.kind)) {
        return ServerCheckResult(
          ok: false,
          statusCode: code,
          latencyMs: ms,
          error: t(
            'HTTP 200 ($ms ms), but this is a web portal — not a readable FTP server or .m3u playlist link.',
            'HTTP 200 পাওয়া গেছে ($ms ms), কিন্তু এটি সাধারণ ওয়েবসাইট — সরাসরি পড়া যায় এমন FTP সার্ভার বা .m3u প্লেলিস্ট লিংক না।',
          ),
        );
      }
      return ServerCheckResult(
        ok: true,
        statusCode: code,
        latencyMs: ms,
        kind: sv.kind,
      );
    } catch (_) {
      sw.stop();
      return ServerCheckResult(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        error: t(
          'Could not reach from your ISP (Timeout / Blocked)',
          'আপনার ISP থেকে কানেক্ট করা যায়নি (টাইমআউট বা ব্লকড)',
        ),
      );
    }
  }

  /// Settings → "Add a server": an IP, a web address or an IPTV (m3u) link. Works out what it is, adds
  /// it, shares it with everyone (an IPTV playlist waits for the owner's OK there), then reads it.
  /// Returns null when added, otherwise what went wrong (in the viewer's words).
  static Future<String?> addServer(String input, {required String Function(String en, String bn) t}) async {
    final text = input.trim();
    if (text.isEmpty) return t('Type an address', 'একটা ঠিকানা লিখুন');
    final targetUrl = text.contains('://') ? text : 'http://$text';
    final r = await probe(_ctx, targetUrl, timeout: const Duration(seconds: 5));
    if (!r.ok) {
      return t("Couldn't reach it (HTTP 200 required) — not saved", 'এই ঠিকানা থেকে রেসপন্স আসেনি (HTTP 200 পাওয়া যায়নি) — সেভ করা হয়নি');
    }
    final sv = await detectServer(_ctx, text, source: 'user');
    if (sv == null) {
      return t("It answers, but it isn't a server Janala can read", 'ঠিকানাটা খোলে, কিন্তু জানালা পড়তে পারে এমন সার্ভার না');
    }
    if (!supportedKinds.contains(sv.kind)) {
      return t('This kind of server (${sv.kind}) works in Janala, not yet in Janala Next', 'এই ধরনের সার্ভার (${sv.kind}) Janala-য় চলে, Janala Next-এ এখনো না');
    }
    final verified = sv.url == targetUrl ? r : await probe(_ctx, sv.url, timeout: const Duration(seconds: 5));
    if (!verified.ok) {
      return t("Server did not return HTTP 200 — not saved", 'সার্ভার থেকে HTTP 200 পাওয়া যায়নি — সেভ করা হয়নি');
    }
    sv
      ..enabled = true
      ..reachable = true
      ..latencyMs = verified.ms;
    servers.value = [...servers.value.where((x) => x.id != sv.id), sv];
    await _saveServers();
    // share it only after strict HTTP 200 verification (an m3u waits for the owner's OK)
    unawaited(http
        .post(dirUri('/v1/servers'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'url': sv.url, 'kind': sv.kind, 'name': sv.name, 'roots': sv.roots}))
        .timeout(const Duration(seconds: 10))
        .then((_) {}, onError: (_) {}));
    if (sv.isLive) {
      // the user's own playlist plays on this device right away: read just this list and show its
      // channels first (no waiting for the owner's approval, for other lists, or for a channel load
      // that is already running — that used to return early and show nothing)
      await _addOwnChannels(sv);
    } else {
      unawaited(_scanStale(only: sv.id));
    }
    return null;
  }

  /// Scan only brand-new never-scanned servers automatically. Already-scanned servers are
  /// only re-scanned when the user explicitly clicks Refresh / Check again (`force: true`).
  static Future<void> _scanStale({bool force = false, String? only}) async {
    final due = servers.value
        .where((x) =>
            x.enabled &&
            x.reachable == true &&
            !x.isLive &&
            supportedKinds.contains(x.kind) &&
            (only == null || x.id == only) &&
            (force || only != null || ((x.lastScan ?? 0) == 0 && (x.lastTry ?? 0) == 0)))
        .toList()
      ..sort((a, b) => (a.latencyMs ?? 9999).compareTo(b.latencyMs ?? 9999));
    if (due.isEmpty) return;
    var titles = 0;
    var done = 0;
    status.value = EngineStatus('scanning', total: due.length);
    _cancel = false;
    var statusAt = 0;
    void report() {
      statusAt = DateTime.now().millisecondsSinceEpoch;
      status.value = EngineStatus('scanning', done: done, total: due.length, titles: titles);
    }

    // phones / PCs: four servers at a time (mostly waiting on the network); TVs & 2 GB RAM projectors:
    // one, so playback & remote stay smooth
    await pool<ServerEntry>(due, constrained ? 1 : 4, (sv, _) async {
      sv.lastTry = DateTime.now().millisecondsSinceEpoch;
      await _saveServers();
      final old = _items[sv.id] ?? const <RawItem>[];
      final got = <RawItem>[];
      var saved = 0;
      try {
        // TVs & 2 GB RAM projectors have tight RAM: cap per-server titles so Android never kills the app
        await for (final it in scanServer(_ctx, sv, cancelled: () => _cancel || (constrained && got.length >= _tvMaxPerServer))) {
          got.add(it);
          titles++;
          // the strip under the top bar: at most ~2 updates a second (1 a second on TVs)
          if (DateTime.now().millisecondsSinceEpoch - statusAt >= (constrained ? 1000 : 400)) report();
          // a server never read before: show its titles while they arrive (coalesced, see _rebuildSoon)
          if (old.isEmpty) {
            _items[sv.id] = got;
            _rebuildSoon();
          }
          // a big server (70 000+ titles): keep what was found so far, in case the app is closed
          if (got.length - saved >= (constrained ? 600 : 5000) && got.length > old.length) {
            saved = got.length;
            // a never-read server keeps showing the live list as it grows
            _items[sv.id] = old.isEmpty ? got : List.of(got);
            await Store.write('items-${sv.id}', got.map((e) => e.toJson()).toList());
          }
        }
      } catch (_) {
        // keep what we had for this server
      }
      done++;
      if (got.isNotEmpty) {
        _items[sv.id] = got;
        sv.lastScan = DateTime.now().millisecondsSinceEpoch;
        await Store.write('items-${sv.id}', got.map((e) => e.toJson()).toList());
        _rebuildSoon();
      }
      await _saveServers();
      report();
    });
    servers.value = [...servers.value];
    await _saveServers();
    _rebuild();
    if (titles > 0) scanDone.value++;
  }

  static bool _loadingChannels = false;

  static void _publishChannels(List<Channel> all, List<ServerEntry> live) {
    if (all.isEmpty) return;
    // a playlist the user added while this load was already running isn't in [live]: keep its channels
    final liveIds = {for (final sv in live) sv.id};
    final ownIds = {
      for (final sv in servers.value)
        if (sv.source == 'user' && sv.isLive && sv.enabled && !liveIds.contains(sv.id)) sv.id,
    };
    if (ownIds.isNotEmpty) all = [...channels.value.where((c) => ownIds.contains(c.serverId)), ...all];
    // one entry per channel name (the fastest server's copy first)
    final seen = <String>{};
    final order = {for (final (i, sv) in live.indexed) sv.id: sv.latencyMs ?? 9999 + i};
    final sorted = List<Channel>.of(all)
      ..sort((a, b) => (order[a.serverId] ?? 9999).compareTo(order[b.serverId] ?? 9999));
    channels.value = [
      for (final c in sorted)
        if (seen.add(c.name.toLowerCase().replaceAll(RegExp(r'\s+|hd$'), ''))) c,
    ];
  }

  static Future<void> _loadChannels({bool probeIfEmpty = false}) async {
    if (_loadingChannels) return;
    _loadingChannels = true;
    try {
      var allLiveServers = servers.value.where((x) => x.enabled && x.isLive).toList();
      if (allLiveServers.isEmpty) {
        await _fetchServerList(force: true);
        allLiveServers = servers.value.where((x) => x.enabled && x.isLive).toList();
      }
      var live = allLiveServers.where((x) => x.reachable == true).toList();
      // Self-heal: if previously cached as unreachable (e.g. old M3U probe timeout or Android 7 TLS),
      // re-probe every enabled Live TV server directly with the fast 4 KB header probe.
      if (live.isEmpty || (probeIfEmpty && channels.value.isEmpty)) {
        if (allLiveServers.isNotEmpty) {
          await pool<ServerEntry>(allLiveServers, 6, (sv, _) async {
            final r = await probe(_ctx, _probeUrl(sv), timeout: const Duration(seconds: 7));
            sv.reachable = r.ok;
            sv.latencyMs = r.ok ? r.ms : null;
          });
          servers.value = [...servers.value];
          await _saveServers();
          _rememberIsp();
          live = allLiveServers.where((x) => x.reachable == true).toList();
        }
      }
      if (live.isEmpty) return;
      final all = <Channel>[];
      await pool<ServerEntry>(live, 4, (sv, _) async {
        try {
          final got = await channelsOf(_ctx, sv);
          if (got.isNotEmpty) {
            sv.lastScan = DateTime.now().millisecondsSinceEpoch;
            all.addAll(got);
            // Publish incrementally so Live TV appears within 1-2 seconds instead of waiting for the slowest server
            _publishChannels(all, live);
          }
        } catch (_) {}
      });
      if (all.isEmpty) return;
      _publishChannels(all, live);
      await Store.write('channels', channels.value.map((c) => c.toJson()).toList());
      await _saveServers();
    } finally {
      _loadingChannels = false;
    }
  }

  static Future<void> _addOwnChannels(ServerEntry sv) async {
    List<Channel> got;
    try {
      got = await channelsOf(_ctx, sv);
    } catch (_) {
      got = const [];
    }
    if (got.isEmpty) {
      // nothing read this time: the normal Live TV load tries again
      unawaited(_loadChannels());
      return;
    }
    sv.lastScan = DateTime.now().millisecondsSinceEpoch;
    channels.value = mergeOwnChannels(got, channels.value, sv.id);
    await Store.write('channels', channels.value.map((c) => c.toJson()).toList());
    await _saveServers();
  }

  /// On-demand Live TV refresh (used by LiveScreen auto-heal & Refresh button).
  static Future<void> refreshChannels() => _loadChannels(probeIfEmpty: true);

  static Future<String> channelUrl(Channel c) async {
    final sv = server(c.serverId);
    return sv == null ? c.url : freshChannelUrl(_ctx, sv, c);
  }

  // ── opening a title ───────────────────────────────────────────────────────

  /// Every playable copy of a title, fastest server first.
  static Future<List<(ServerEntry, Resolved)>> resolve(Title t) async {
    final out = <(ServerEntry, Resolved)>[];
    final srcs = t.sources.where((r) => server(r.serverId)?.reachable == true).toList()
      ..sort((a, b) => (server(a.serverId)?.latencyMs ?? 9999).compareTo(server(b.serverId)?.latencyMs ?? 9999));
    await Future.wait(srcs.map((r) async {
      final sv = server(r.serverId)!;
      try {
        final res = await resolveItem(_ctx, sv, r).timeout(const Duration(seconds: 20));
        if (res.files.isNotEmpty || (res.episodes?.isNotEmpty ?? false)) out.add((sv, res));
        if (res.poster != null && t.poster == null) {
          t.poster = res.poster;
          changed.value++;
        }
      } catch (_) {}
    }));
    out.sort((a, b) => (a.$1.latencyMs ?? 9999).compareTo(b.$1.latencyMs ?? 9999));
    return out;
  }

  // ── posters & story ───────────────────────────────────────────────────────

  static final _metaQueue = <Title>[];
  static int _metaRunning = 0;
  static Timer? _metaNotifyT;

  /// Ask for details of titles that are on screen (LIFO so currently visible cards load first).
  static void wantMeta(Title t) {
    if (_metas.containsKey(t.key)) return;
    final idx = _metaQueue.indexOf(t);
    if (idx >= 0) {
      // bump to highest priority (tail) when scrolled back into view
      if (idx != _metaQueue.length - 1) {
        _metaQueue.removeAt(idx);
        _metaQueue.add(t);
      }
      return;
    }
    if (_metaQueue.length >= 36) _metaQueue.removeAt(0);
    _metaQueue.add(t);
    _pumpMeta();
  }

  static void _bumpMetaChanged() {
    _metaNotifyT ??= Timer(const Duration(milliseconds: 220), () {
      _metaNotifyT = null;
      changed.value++;
    });
  }

  static void _pumpMeta() {
    if (_playbackActive) return;
    final maxConc = constrained ? (_running ? 2 : 3) : 8;
    while (_metaRunning < maxConc && _metaQueue.isNotEmpty) {
      final t = _metaQueue.removeLast();
      if (_metas.containsKey(t.key)) continue;
      _metaRunning++;
      _metas[t.key] = null;
      fetchMeta(t.title, t.year, t.type).then((m) {
        if (m != null) {
          _metas[t.key] = m;
          applyMeta(t, m);
          _bumpMetaChanged();
        }
      }).whenComplete(() {
        _metaRunning--;
        _metaSaveT?.cancel();
        _metaSaveT = Timer(const Duration(seconds: 3), () => Store.write('metas', {for (final e in _metas.entries) if (e.value != null) e.key: e.value!.toJson()}));
        _pumpMeta();
      });
    }
  }

  // ── adding a server by hand ───────────────────────────────────────────────

  static Future<void> setEnabled(ServerEntry sv, bool on) async {
    sv.enabled = on;
    servers.value = [...servers.value];
    await _saveServers();
    _rebuild();
  }

  static void stopScan() => _cancel = true;
}

class ServerCheckResult {
  const ServerCheckResult({
    required this.ok,
    this.statusCode = 0,
    this.latencyMs = 0,
    this.kind = '',
    this.channelCount = 0,
    this.sampleChannels = const [],
    this.isSingleStream = false,
    this.error,
  });

  final bool ok;
  final int statusCode;
  final int latencyMs;
  final String kind;
  final int channelCount;
  final List<String> sampleChannels;
  final bool isSingleStream;
  final String? error;
}

/// A playlist the user just added goes first (so a same-named channel from another list can't hide it),
/// then every other channel not from that playlist; one entry per channel name, like the Live TV list.
List<Channel> mergeOwnChannels(List<Channel> own, List<Channel> existing, String serverId) {
  final seen = <String>{};
  String k(Channel c) => c.name.toLowerCase().replaceAll(RegExp(r'\s+|hd$'), '');
  return [
    for (final c in [...own, ...existing.where((x) => x.serverId != serverId)])
      if (seen.add(k(c))) c,
  ];
}

/// Saved JSON → app objects (runs inside the background isolate of [Store.readMany]; top-level so it can be sent there).
Object? _parseStored(String name, dynamic j) => _parseStoredCapped(name, j, null);
Object? _parseStoredTv(String name, dynamic j) => _parseStoredCapped(name, j, Engine._tvMaxPerServer);

Object? _parseStoredCapped(String name, dynamic j, int? cap) {
  if (name.startsWith('items-')) {
    if (j is! List) return null;
    final out = <RawItem>[];
    for (final m in j.whereType<Map>().take(cap ?? j.length)) {
      try {
        out.add(RawItem.fromJson(Map<String, dynamic>.from(m)));
      } catch (_) {}
    }
    return out;
  }
  if (name == 'metas') {
    if (j is! Map) return null;
    final out = <String, Meta?>{};
    for (final e in j.entries) {
      if (e.value is Map) {
        try {
          out['${e.key}'] = Meta.fromJson(Map<String, dynamic>.from(e.value as Map));
        } catch (_) {}
      }
    }
    return out;
  }
  if (name == 'channels') {
    if (j is! List) return null;
    final out = <Channel>[];
    for (final c in j.whereType<Map>()) {
      try {
        out.add(Channel.fromJson(Map<String, dynamic>.from(c)));
      } catch (_) {}
    }
    return out;
  }
  return null;
}

List<Title> _buildCatalogIsolate((List<RawItem>, Map<String, Meta>) args) => buildCatalog(args.$1, args.$2);

List<Title> _findCatalogIsolate((List<Title>, String) args) {
  final (list, q) = args;
  final w = q.trim().toLowerCase();
  for (final (id, en, bn) in browseCats) {
    if (id != 'all' && (w == en.toLowerCase() || w == bn || w == id.toLowerCase())) return byCategory(list, id);
  }
  return s.search(list, q);
}
