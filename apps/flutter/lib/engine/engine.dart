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
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/catalog.dart';
import '../core/connectors.dart';
import '../core/detect.dart';
import '../core/http.dart';
import '../core/net.dart';
import '../core/parse.dart' show isCamItem, withoutCam;
import '../core/search.dart' as s;
import '../core/types.dart';
import '../features/live_tv/domain/isp_channel_probe.dart' show channelQuality;
import 'meta.dart';
import 'store.dart';
import '../features/live_tv/domain/live_cats.dart' show liveCatRank, liveInfo;
import 'channel_health.dart';
import 'channel_video.dart';
import 'hello.dart';
import 'live_switch.dart';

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
  /// true while the title list is being (re)built in the background (e.g. saved titles right after start):
  /// search must not say "not found" yet
  static final building = ValueNotifier<bool>(false);
  /// true until the saved lists are read from this device
  static final opening = ValueNotifier<bool>(true);
  /// true until the first server check has ended, and during every later one. Between its steps [status] is 'idle',
  /// so "no server answered" must wait for this, not only for [status].
  static final starting = ValueNotifier<bool>(true);
  /// everything an empty page listens to before it may say that nothing was found
  static final waiting = Listenable.merge([opening, building, starting, status]);
  static final channels = ValueNotifier<List<Channel>>([]);
  static final status = ValueNotifier<EngineStatus>(const EngineStatus('idle'));
  static final isp = ValueNotifier<String?>(null);

  /// bumped when a poster/story arrives or progress/lists change (rows re-read)
  static final changed = ValueNotifier<int>(0);

  /// one-shot "scan finished" signal for the little done card
  static final scanDone = ValueNotifier<int>(0);
  /// 2-letter country code when connecting from outside Bangladesh (one-time helpful notice)
  static final outsideBdCountry = ValueNotifier<String?>(null);

  static final _items = <String, List<RawItem>>{};
  static final _metas = <String, Meta?>{};
  static Timer? _rebuildT, _metaSaveT;

  static Future<void> init() async {
    try {
      await _init();
    } finally {
      opening.value = false; // a big list is still being put together after this: [building]
    }
  }

  static Future<void> _loadSavedCatalog() async {
    // Only hydrate enabled servers that aren't known unreachable; load in parallel batches (3 at a time)
    // instead of sequentially so Android TVs don't stall for >8 s on startup.
    final activeServers = servers.value.where((sv) => sv.enabled && sv.reachable != false).toList();
    final cap = tv ? _tvMaxPerServer : null;
    final metasFuture = Store.read('metas').then((m) {
      if (m is Map) {
        for (final e in m.entries) {
          if (e.value is Map) {
            try {
              _metas['${e.key}'] = Meta.fromJson(Map<String, dynamic>.from(e.value as Map));
            } catch (_) {}
          }
        }
      }
    }).catchError((_) {});
    for (var i = 0; i < activeServers.length; i += 3) {
      final batch = activeServers.sublist(i, math.min(i + 3, activeServers.length));
      await Future.wait(batch.map((sv) async {
        try {
          final parsed = await Store.readParsed<List<RawItem>>('items-${sv.id}', (items) => _parseItems(items, cap));
          if (parsed != null) _items[sv.id] = parsed;
        } catch (_) {}
      }));
    }
    await metasFuture;
    _rebuild();
  }

  static Future<void> _init() async {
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
    _asn = prefs.getInt('asn') ?? 0;
    isp.value = prefs.getString('isp');
    await Future.wait([
      Store.read('servers').then((sv) {
        if (sv is List) {
          final list = <ServerEntry>[];
          for (final m in sv.whereType<Map>()) {
            try {
              list.add(ServerEntry.fromJson(Map<String, dynamic>.from(m)));
            } catch (_) {}
          }
          servers.value = list;
        }
      }).catchError((_) {}),
      Store.read('channels').then((ch) {
        if (ch is List) {
          final list = <Channel>[];
          for (final c in ch.whereType<Map>()) {
            try {
              list.add(Channel.fromJson(Map<String, dynamic>.from(c)));
            } catch (_) {}
          }
          _copies = list;
        }
      }).catchError((_) {}),
      ChannelHealth.load(_asn).catchError((_) {}),
    ]);
    _applyHealth();
    if (_copies.isNotEmpty) _scheduleHealth();
    if (constrained && servers.value.isNotEmpty) {
      // Android TV / low-RAM: finish init immediately so Home opens in <1 s, while saved catalogs hydrate in background
      building.value = true;
      unawaited(_loadSavedCatalog());
    } else {
      await _loadSavedCatalog();
    }
  }

  // ── catalog ───────────────────────────────────────────────────────────────

  static Map<String, Title> _byKey = const {};
  static int _rebuildSeq = 0;

  static void _applyCatalog(List<Title> built) {
    _byKey = {for (final t in built) t.key: t};
    catalog.value = built;
    building.value = false;
  }

  static void _rebuild() {
    final ok = {for (final sv in servers.value) if (sv.enabled && sv.reachable != false) sv.id};
    final all = <RawItem>[];
    for (final e in _items.entries) {
      if (ok.contains(e.key)) all.addAll(e.value);
    }
    final noCam = hideCam;
    final metaCopy = <String, Meta>{for (final e in _metas.entries) if (e.value != null) e.key: e.value!};
    final seq = ++_rebuildSeq;
    // Offload large catalog merges/sorts to a background Dart Isolate so 2 GB RAM Android TVs never stutter.
    if (!kIsWeb && all.length > 500) {
      building.value = true;
      compute(_buildCatalogIsolate, (all, metaCopy, noCam)).then((built) {
        if (seq == _rebuildSeq) _applyCatalog(built);
      }).catchError((_) {
        if (seq == _rebuildSeq) _applyCatalog(_buildCatalogIsolate((all, metaCopy, noCam)));
      });
      return;
    }
    _applyCatalog(_buildCatalogIsolate((all, metaCopy, noCam)));
  }

  /// #148: leave out copies filmed in a cinema (CAM); a title with only a CAM copy is hidden until a better one arrives
  static bool get hideCam => prefs.getBool('ui:hide-cam') ?? false;
  static set hideCam(bool v) {
    prefs.setBool('ui:hide-cam', v);
    _rebuild();
  }

  static void _rebuildSoon() {
    if (catalog.value.isEmpty) building.value = true; // titles are on their way: an empty page keeps waiting
    _rebuildT?.cancel();
    _rebuildT = Timer(const Duration(milliseconds: 600), _rebuild);
  }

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
  static final _players = <Object>{};
  static bool get _playbackActive => _players.isNotEmpty;

  /// a film or channel is on screen
  static bool get playing => _playbackActive;

  /// Pause background catalog scanning and metadata fetching while a video is actively playing
  /// so TVs, 2 GB RAM projectors, and phones dedicate 100% of CPU & Wi-Fi bandwidth to smooth playback.
  /// [owner]: the small and the big Live TV player overlap for a moment when one takes over from the other.
  static void setPlaybackActive(bool active, Object owner) {
    active ? _players.add(owner) : _players.remove(owner);
    // after this frame's work: players start and end inside a build, and Live TV's strip listens to this
    scheduleMicrotask(() {
      ChannelHealth.paused.value = _playbackActive;
      Hello.pingNow();
    });
    if (_playbackActive) {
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
    starting.value = true;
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
          servers.value.any(_liveListDue);
      if (needLiveNow) {
        await _loadChannels(probeIfEmpty: force || channels.value.isEmpty);
      }
      // the ~1000 known BDIX servers built into the app: on a first install (and on any network
      // where nothing answers yet) the phone tries them all once and keeps what works
      final key = 'known-done:$_asn';
      if (!(prefs.getBool(key) ?? false) || (force && !servers.value.any((x) => x.reachable == true))) {
        await _discoverKnown();
        await prefs.setBool(key, true);
        if (channels.value.isEmpty ||
            servers.value.any(_liveListDue)) {
          await _loadChannels(probeIfEmpty: channels.value.isEmpty);
        }
      }
      if (!_playbackActive) {
        await _scanStale(force: force);
      }
    } finally {
      _running = false;
      autoRecheck.value = false;
      status.value = const EngineStatus('idle');
      starting.value = false;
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
    final probeConc = constrained ? 4 : 16;
    // in chunks of 100, saving how far it got after each
    for (var c = 0; c < todo.length; c += 100) {
    final chunk = todo.sublist(c, c + 100 > todo.length ? todo.length : c + 100);
    await pool<(String, String)>(chunk, probeConc, (k, _) async {
      final r = await probe(_ctx, k.$1, timeout: const Duration(seconds: 3));
      if (r.ok) {
        final sv = await detectServer(_ctx, k.$1, name: k.$2);
        if (sv != null && supportedKinds.contains(sv.kind) && !found.any((x) => x.id == sv.id) && !have.contains(sv.id)) {
          sv.reachable = true;
          sv.latencyMs = r.ms;
          found.add(sv);
        }
      }
      done++;
      if (!constrained || done == todo.length || done % 10 == 0) {
        status.value = EngineStatus('checking', done: done, total: todo.length);
      }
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

  /// check servers 6 at a time (3 on low-RAM / budget TVs so weak Wi-Fi and CPU never freeze)
  static Future<void> _check(List<ServerEntry> list) async {
    if (list.isEmpty) return;
    var done = 0;
    status.value = EngineStatus('checking', total: list.length);
    await pool<ServerEntry>(list, constrained ? 3 : 6, (sv, _) async {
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

  static const _outsideBdKey = 'outside-bd-seen';
  static void _noteCountry(dynamic raw) {
    final cc = '${raw ?? ''}'.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(cc) || cc == 'BD') return;
    if (prefs.getBool(_outsideBdKey) == true) return;
    outsideBdCountry.value = cc;
  }

  static void dismissOutsideBd() {
    outsideBdCountry.value = null;
    unawaited(prefs.setBool(_outsideBdKey, true));
  }

  static Future<bool> _confirmIsp() async {
    if (_asn == 0) return false;
    try {
      final r = await http.get(dirUri('/v1/whoami')).timeout(const Duration(seconds: 6));
      if (r.statusCode != 200) return false;
      final j = jsonDecode(r.body) as Map;
      _noteCountry(j['country']);
      final asn = (j['asn'] as num?)?.toInt() ?? 0;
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
        _noteCountry(j['country']);
        _asn = (j['asn'] as num?)?.toInt() ?? 0;
        isp.value = j['isp'] as String?;
        if (_asn != 0) unawaited(ChannelHealth.switchAsn(_asn).then((_) => _applyHealth()));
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
    if (uri == null || !uri.hasScheme || uri.host.isEmpty || !isAllowedServerUrl(targetUrl)) {
      return ServerCheckResult(ok: false, error: t('Invalid URL format', 'সঠিক লিংক দিন (যেমন http://... বা https://...)'));
    }
    final sw = Stopwatch()..start();
    try {
      final address = normalizeUrl(targetUrl);
      final res = await _ctx.http(HttpReq(address, headers: playerHeaders, timeout: const Duration(seconds: 7)));
      sw.stop();
      final ms = sw.elapsedMilliseconds;
      final code = res.status;
      // 401 / 403 at the front door is normal for some movie servers (#5): what is behind it decides
      if ((code < 200 || code >= 300) && code != 401 && code != 403) {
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
      final body = res.text;
      final head = body.length > 4000 ? body.substring(0, 4000) : body;
      final looksM3u = isChannelList(body) || targetUrl.toLowerCase().contains('.m3u');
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
          server: await detectFrom(_ctx, address, res, source: 'user'),
        );
      }
      // any website opens: it "works" only when there is something in it to read
      final found = await detectFrom(_ctx, address, res, source: 'user');
      return ServerCheckResult(
        ok: found != null,
        statusCode: code,
        latencyMs: ms,
        kind: found?.kind ?? '',
        server: found,
        error: found == null ? _nothingToRead(t) : null,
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

  /// Settings → "Share servers I add with everyone" (same as Normal Janala, on unless switched off)
  static bool get shareServers => prefs.getBool('share-servers') ?? true;
  static set shareServers(bool v) => unawaited(prefs.setBool('share-servers', v));

  static void _share(ServerEntry sv) {
    if (!shareServers || (sv.kind == 'm3u' && (!sv.shared || isPersonalLink(sv.url)))) return;
    unawaited(http
        .post(dirUri('/v1/servers'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'url': stripSecrets(sv.url), 'kind': sv.kind, 'name': sv.name, 'roots': sv.roots}))
        .timeout(const Duration(seconds: 10))
        .then((_) {}, onError: (_) {}));
  }

  static ServerEntry? _lastAdded;

  /// The playlist just added with [addServer], if the viewer can be asked to share it; null = don't ask.
  static ServerEntry? askToShare() {
    final sv = _lastAdded;
    return sv == null || !shareServers || sv.kind != 'm3u' || sv.shared || isPersonalLink(sv.url) ? null : sv;
  }

  static Future<void> sharePlaylist(ServerEntry sv) async {
    sv.shared = true;
    await _saveServers();
    _share(sv);
  }

  static String _nothingToRead(String Function(String en, String bn) t) =>
      t("The site opens, but no movie server Janala can read was found on it. Add the FTP / movie server's own link, or send the link on Telegram and we'll add it.", 'সাইটটা খোলে, কিন্তু এর ভেতরে জানালা পড়তে পারে এমন কোনো মুভি সার্ভার পাওয়া যায়নি। FTP/মুভি সার্ভারের সরাসরি লিংক দিন, বা লিংকটা Telegram-এ পাঠান — আমরা যোগ করে দেব।');

  /// Settings → "Add a server": an IP, a web address or an IPTV (m3u) link. Works out what it is, adds
  /// it, shares it if the viewer allows that (an IPTV playlist only after a yes), then reads it.
  /// Returns null when added, otherwise what went wrong (in the viewer's words).
  /// [tested]: what testServerUrl just found there, so "works" and "added" can't disagree.
  static Future<String?> addServer(String input, {required String Function(String en, String bn) t, ServerEntry? tested}) async {
    final text = input.trim();
    if (text.isEmpty) return t('Type an address', 'একটা ঠিকানা লিখুন');
    final targetUrl = text.contains('://') ? text : 'http://$text';
    // #5: no short probe first: it failed on slow servers and on ones whose front page is 403/404 and said
    // "couldn't reach it" for a server that works. Detection opens the address itself; only when it finds nothing
    // a probe tells "doesn't open from this internet" apart from "opens, but Janala can't read it".
    ServerEntry? found = tested;
    try {
      found ??= await detectServer(_ctx, text, source: 'user');
    } catch (_) {
      found = null;
    }
    if (found == null) {
      final r = await probe(_ctx, targetUrl, timeout: const Duration(seconds: 10));
      return r.ok
          ? _nothingToRead(t)
          : t("Couldn't reach it from this internet — not saved", 'এই ইন্টারনেট থেকে ঠিকানাটা খোলে না — সেভ করা হয়নি');
    }
    final sv = found;
    if (!supportedKinds.contains(sv.kind)) {
      return t('This kind of server (${sv.kind}) works in Janala, not yet in Janala Next', 'এই ধরনের সার্ভার (${sv.kind}) Janala-য় চলে, Janala Next-এ এখনো না');
    }
    // detection already opened it from this network; the probe only measures speed
    final verified = await probe(_ctx, sv.url, timeout: const Duration(seconds: 10));
    sv
      ..enabled = true
      ..reachable = true
      ..latencyMs = verified.ok ? verified.ms : null;
    servers.value = [...servers.value.where((x) => x.id != sv.id), sv];
    await _saveServers();
    // an m3u is shared only when the viewer says yes (askToShare → sharePlaylist)
    _lastAdded = sv;
    _share(sv);
    if (sv.isLive) {
      await _addChannelsOf(sv);
      _rebuild();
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
    // phones / PCs: two servers at a time; TVs & 2 GB RAM projectors: one, so playback & remote stay smooth
    await pool<ServerEntry>(due, constrained ? 1 : 2, (sv, _) async {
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
          if (titles % (constrained ? 500 : 50) == 0) status.value = EngineStatus('scanning', done: done, total: due.length, titles: titles);
          // a big server (70 000+ titles): keep what was found so far, in case the app is closed
          if (got.length - saved >= (constrained ? 600 : 5000) && got.length > old.length) {
            saved = got.length;
            _items[sv.id] = List.of(got);
            await Store.write('items-${sv.id}', got.map((e) => e.toJson()).toList());
            if (old.isEmpty) _rebuildSoon(); // a first look: show titles as they come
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
      status.value = EngineStatus('scanning', done: done, total: due.length, titles: titles);
    });
    servers.value = [...servers.value];
    await _saveServers();
    _rebuild();
    if (titles > 0) scanDone.value++;
  }

  static bool _loadingChannels = false;

  /// lists added while the servers' lists are being read: that round began without them and must not drop them
  static final _justAdded = <String, List<Channel>>{};

  /// a server the viewer just added: its own list alone, at once, also while the others are being read
  static Future<void> _addChannelsOf(ServerEntry sv) async {
    sv.lastTry = DateTime.now().millisecondsSinceEpoch;
    final List<Channel> got;
    try {
      got = await channelsOf(_ctx, sv);
    } catch (_) {
      return; // the next round asks again
    }
    if (got.isEmpty) return;
    sv.lastScan = DateTime.now().millisecondsSinceEpoch;
    if (_loadingChannels) _justAdded[sv.id] = got;
    _publishChannels([..._copies.where((c) => c.serverId != sv.id), ...got], servers.value.where((x) => x.enabled && x.isLive).toList());
    await Store.write('channels', _copies.map((c) => c.toJson()).toList());
    _scheduleHealth();
    await _saveServers();
  }

  static void _publishChannels(List<Channel> all, List<ServerEntry> live) {
    if (all.isEmpty) return;
    final read = {for (final c in all) c.serverId};
    all = [
      ...all,
      for (final e in _justAdded.entries)
        if (!read.contains(e.key) && servers.value.any((x) => x.id == e.key && x.enabled)) ...e.value,
    ];
    final order = {for (final (i, sv) in live.indexed) sv.id: sv.latencyMs ?? 9999 + i};
    _copies = List<Channel>.of(all)
      ..sort((a, b) => (order[a.serverId] ?? 9999).compareTo(order[b.serverId] ?? 9999));
    channelLists.value++;
    _applyHealth();
  }

  // ── which channels play on this internet ──────────────────────────────────

  /// every copy of every channel from all live servers (before "works here" filtering)
  static List<Channel> _copies = [];

  /// Settings: show every channel, even those that don't play on this internet
  static final liveShowAll = ValueNotifier<bool>(false);

  /// the ♥ channels, by [liveKey]
  static Set<String> liveFavs() => (prefs.getStringList('live:favs') ?? const <String>[]).toSet();

  /// hearts came from a linked device or a backup: channels the check left out may have to come back
  static void liveFavsArrived() => _applyHealth();

  /// phone, Settings: a channel opens straight in full screen, without the small player
  static bool get liveFullFirst => prefs.getBool('live:full') ?? false;
  static void setLiveFullFirst(bool v) => prefs.setBool('live:full', v);

  static void setLiveShowAll(bool v) {
    liveShowAll.value = v;
    prefs.setBool('live:show-all', v);
    _applyHealth();
  }

  static void _applyHealth() {
    liveShowAll.value = prefs.getBool('live:show-all') ?? false;
    channels.value = listedChannels(_copies, favs: liveFavs(), showAll: liveShowAll.value);
  }

  /// One entry per channel name (fastest working copy first). Channels that don't play on this
  /// ISP are left out; before the first full check, the not-yet-checked ones are shown after the
  /// working ones. If nothing passed at all, nothing is hidden (the check itself must be broken).
  /// A favourite (♥) never disappears by itself: one that got no answer comes last.
  static List<Channel> listedChannels(List<Channel> copies, {Set<String> favs = const {}, bool showAll = false}) {
    final filter = !showAll && ChannelHealth.anyOk;
    final ok = <Channel>[], unknown = <Channel>[], kept = <Channel>[];
    for (final c in copies) {
      final st = ChannelHealth.state(c);
      if (!filter || st == true) {
        ok.add(c);
      } else if (st == null && !ChannelHealth.fullPass) {
        unknown.add(c);
      } else if (favs.contains(liveKey(c))) {
        kept.add(c);
      }
    }
    final seen = <String>{};
    return [
      for (final c in [...ok, ...unknown, ...kept])
        if (seen.add(c.name.toLowerCase().replaceAll(RegExp(r'\s+|hd$'), ''))) c,
    ];
  }

  static Timer? _healthT;
  static void _scheduleHealth() {
    _healthT?.cancel();
    // give the app a calm start first (TV boxes are slow while everything loads)
    _healthT = Timer(Duration(seconds: tv ? 25 : 4), () {
      final weak = tv || lowRam;
      if (weak) ChannelHealth.every = const Duration(milliseconds: 2500);
      final favs = liveFavs();
      final list = _copies;
      unawaited(ChannelHealth.run(
        List.of(list),
        _probeChannel,
        hosts: weak ? 6 : 40,
        workers: weak ? 3 : 24,
        onChange: _applyHealth,
        // the favourites, then the categories as Live TV shows them (Bangladesh, Bangla News, …)
        order: (c) => favs.contains(liveKey(c)) ? 0 : 1 + liveInfo(c).cats.map(liveCatRank).fold(99, math.min),
        probeVideo: (c) => _probeChannel(c, video: true),
      ).then((_) {
        // lists that arrived meanwhile have to be checked too, not only at the next start
        if (!identical(_copies, list)) _scheduleHealth();
      }));
    });
  }

  static final _m3u8 = RegExp(r'\.m3u8?(\?|$)', caseSensitive: false);

  /// can this copy be played here, and how fast does it answer? (4 KB of its playlist / stream, real status code)
  /// [video]: its newest piece of video must be there too
  static Future<Probed> _probeChannel(Channel c, {bool video = false}) async {
    try {
      final url = await channelUrl(c, maxAge: const Duration(seconds: 60)).timeout(const Duration(seconds: 6));
      final w = Stopwatch()..start();
      final r = await _ctx.http(HttpReq(url, headers: const {'User-Agent': 'VLC/3.0.18'}, timeout: const Duration(seconds: 4), maxBytes: video ? 524288 : 4096));
      final ms = w.elapsedMilliseconds;
      const no = (ms: null, answered: true);
      if (r.status < 200 || r.status >= 400) return no;
      final head = r.text.trimLeft();
      // a web page instead of a channel: a login page, or the ISP's "pay your bill" page while the line is cut off
      if (head.startsWith('<!') || head.toLowerCase().startsWith('<html')) return (ms: null, answered: false);
      if (_m3u8.hasMatch(url) && !isPlaylist(r.text)) return no;
      if (video && !await videoAnswers(_ctx.http, r.url.isEmpty ? url : r.url, r.text)) return no;
      return (ms: ms, answered: true);
    } catch (_) {
      return (ms: null, answered: false);
    }
  }

  /// the player could not play this channel: check it once more (a short network blip must not
  /// hide a good channel) and, if it really doesn't answer, leave it out on this network
  static Future<void> channelFailed(String id) async {
    await ChannelHealth.failed(_copies.where((c) => c.id == id).toList(), _probeChannel, all: _copies);
    _applyHealth();
  }

  /// the player got no picture from this copy ([slow]: one that stops again and again)
  static Future<void> copyFailed(Channel c, {required bool slow}) async {
    if (_asn == 0) return;
    await ChannelHealth.copyFailed(c, slow: slow, probe: _probeChannel, all: _copies);
    _applyHealth();
  }

  /// the line works right now (some servers known to answer do): only then a silent channel is really off
  static Future<bool> lineWorks() async => await ChannelHealth.lineUp(_probeChannel, saved: _copies) == true;

  /// a picture came: it plays here, whatever the check said
  static void channelPlayed(Channel c) {
    if (_asn == 0 || ChannelHealth.playsHere(c)) return;
    ChannelHealth.played(c);
    _applyHealth();
  }

  /// bumps when the servers' channel lists were read (not on every step of the check)
  static final channelLists = ValueNotifier<int>(0);

  /// a live server whose list was never read; one that sent nothing is asked again after a day (it made the app
  /// download every server's list again at each start)
  static bool _liveListDue(ServerEntry x) =>
      x.isLive &&
      x.enabled &&
      x.reachable == true &&
      (x.lastScan ?? 0) == 0 &&
      DateTime.now().millisecondsSinceEpoch - (x.lastTry ?? 0) > const Duration(days: 1).inMilliseconds;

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
        sv.lastTry = DateTime.now().millisecondsSinceEpoch;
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
      await Store.write('channels', _copies.map((c) => c.toJson()).toList());
      _scheduleHealth();
      await _saveServers();
    } finally {
      _justAdded.clear();
      _loadingChannels = false;
    }
  }

  /// the listed channel behind a player item (its id can repeat on another server, so the name counts too)
  static Channel liveChannel(String id, String name, String url) {
    Channel? byId;
    for (final c in _copies) {
      if (c.id != id) continue;
      if (c.url == url || c.name == name) return c;
      byId ??= c;
    }
    return byId ?? Channel(id: id, serverId: '', name: name, url: url);
  }

  /// Every copy of [c]'s channel that may play here: [c] first, then those known to play and not slow, then the
  /// best picture, then the quickest.
  static List<Channel> liveCopies(Channel c) {
    final k = liveKey(c);
    final l = [
      for (final x in _copies)
        if (x.url != c.url && liveKey(x) == k && ChannelHealth.state(x) != false) x,
    ];
    final at = {for (final (i, x) in l.indexed) x: i};
    l.sort((a, b) {
      final s = liveCopyStep(a) - liveCopyStep(b);
      if (s != 0) return s;
      final q = channelQuality(b.name).compareTo(channelQuality(a.name));
      if (q != 0) return q;
      final v = ChannelHealth.speed(a) - ChannelHealth.speed(b);
      return v != 0 ? v : at[a]!.compareTo(at[b]!);
    });
    return [c, ...l];
  }

  /// On-demand Live TV refresh (used by LiveScreen auto-heal & Refresh button).
  static Future<void> refreshChannels() => _loadChannels(probeIfEmpty: true);

  static Future<String> channelUrl(Channel c, {Duration maxAge = Duration.zero}) async {
    final sv = server(c.serverId);
    if (sv == null) return c.url;
    final url = freshChannelUrl(_ctx, sv, c, maxAge: maxAge);
    // right before playing: a panel that is slow to answer must not hold the player up
    return maxAge > Duration.zero ? url : url.timeout(const Duration(seconds: 4), onTimeout: () => c.url);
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
        var res = await resolveItem(_ctx, sv, r).timeout(const Duration(seconds: 20));
        if (hideCam) {
          res = Resolved(
            files: withoutCam(res.files),
            episodes: res.episodes == null
                ? null
                : [
                    for (final e in res.episodes!)
                      if (withoutCam(e.files) case final f when f.isNotEmpty) Episode(season: e.season, episode: e.episode, title: e.title, files: f),
                  ],
            poster: res.poster,
            partial: res.partial,
          );
        }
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
    this.server,
  });

  final bool ok;
  final int statusCode;
  final int latencyMs;
  final String kind;
  final int channelCount;
  final List<String> sampleChannels;
  final bool isSingleStream;
  final String? error;

  /// what was found there, ready to be added
  final ServerEntry? server;
}

List<Title> _buildCatalogIsolate((List<RawItem>, Map<String, Meta>, bool) args) =>
    buildCatalog(args.$3 ? [for (final it in args.$1) if (!isCamItem(it)) it] : args.$1, args.$2);

/// a server's saved titles (JSON list) → items; [cap] keeps TVs inside their RAM limit
List<RawItem> _parseItems(dynamic items, int? cap) {
  final parsed = <RawItem>[];
  if (items is! List) return parsed;
  for (final m in items.whereType<Map>().take(cap ?? items.length)) {
    try {
      parsed.add(RawItem.fromJson(Map<String, dynamic>.from(m)));
    } catch (_) {}
  }
  return parsed;
}

List<Title> _findCatalogIsolate((List<Title>, String) args) {
  final (list, q) = args;
  final w = q.trim().toLowerCase();
  for (final (id, en, bn) in browseCats) {
    if (id != 'all' && (w == en.toLowerCase() || w == bn || w == id.toLowerCase())) return byCategory(list, id);
  }
  return s.search(list, q);
}
