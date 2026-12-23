/// Live TV: channels from the live servers that work on this internet, grouped by category.
library;

import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/chan_match.dart';
import '../../../../core/types.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/live_switch.dart';
import '../../../../engine/sync.dart';
import '../../../../engine/channel_health.dart';
import '../../../../ui/view_prefs.dart';
import '../../data/isp_channel_prober.dart';
import '../../domain/channel_logo.dart';
import '../../domain/isp_channel_probe.dart';
import '../../domain/live_cats.dart';
import '../widgets/live_cat_chip.dart';
import '../providers/live_tv_providers.dart';
import '../score_only_dialog.dart';
import '../../../../ui/app.dart';
import '../widgets/channel_search.dart';
import '../widgets/inline_live_player.dart';
import 'football_screen.dart';
import '../../../playback/data/external_players.dart';
import '../../../playback/presentation/screens/player_screen.dart';
import '../../../../ui/widgets.dart';

class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key});
  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  String group = '';
  List<String> query = const [];
  List<FbMatch> fbMatches = const [];
  List<FbMatch> crMatches = const [];
  String sportTab = 'football';
  List<FbMatch> get matches => sportTab == 'cricket' ? crMatches : fbMatches;
  final Map<String, Channel?> _activeChans = {};
  final Set<String> _deadKeys = {};
  final Map<String, Channel> _livePick = {};
  Set<String> _favKeys = {};
  Timer? _fbT;
  int _probeSeq = 0;

  /// the channel in the small player at the top (like Normal Janala); null = none
  Channel? _cur;

  /// the copy the small player really shows (it moves to another server by itself when one stalls)
  Channel? _curCopy;
  /// true while the full-screen player is open: the small one is taken down so only one plays
  bool _fullOpen = false;
  List<Channel> _allChannels = const [];

  /// hearts changed on a linked device
  void _onFavsSynced() {
    if (!mounted) return;
    setState(() {
      _favKeys = Engine.liveFavs();
      _changes++;
    });
    Engine.liveFavsArrived();
  }

  void _toggleFav(Channel c) {
    final k = _chanKey(c);
    final next = Set<String>.from(_favKeys);
    final added = next.add(k);
    if (!added) next.remove(k);
    Engine.prefs.setStringList('live:favs', next.toList());
    setState(() {
      _favKeys = next;
      _changes++;
    });
    SyncEngine.pushSoon();
    toast(
      context,
      added
          ? t('Added ${c.name} to Favourites ♥', '${c.name} পছন্দের তালিকায় যোগ হয়েছে ♥')
          : t('Removed ${c.name} from Favourites', '${c.name} পছন্দের তালিকা থেকে সরানো হয়েছে'),
    );
  }

  String _chanKey(Channel c) => liveKey(c);

  /// The order (what plays here first, the quick ones before the slow ones) is set when the page or a category opens and
  /// when a check finishes while the top of the list shows. In between nothing moves under the viewer's finger.
  final _scroll = ScrollController();
  final Map<String, int> _speed = {}; // 0 fast · 1 normal · 2 slow · 3 not checked yet
  final Map<String, int> _place = {};
  bool _sortDue = true;
  void _sortAgain() {
    if (mounted) setState(() => _sortDue = true);
  }

  void _sortIfAtTop() {
    if (!_scroll.hasClients || _scroll.offset < 200) _sortAgain();
  }

  void _onTab() {
    if (AppState.tab.value == 3) _sortIfAtTop();
  }

  /// Everything the page works out from thousands of channels; kept until something it depends on changes.
  _LiveList? _view;
  List<Channel>? _viewOf;
  Set<String>? _viewHidden;
  int _changes = 0, _viewChanges = -1; // dead channels and better copies found while searching

  _LiveList _list(List<Channel> raw) {
    final hidden = ViewPrefs.liveHidden.value;
    if (_view != null && !_sortDue && identical(_viewOf, raw) && identical(_viewHidden, hidden) && _viewChanges == _changes) return _view!;
    _viewOf = raw;
    _viewHidden = hidden;
    _viewChanges = _changes;
    if (_sortDue) {
      _sortDue = false;
      _speed.clear();
      _place.clear();
      for (final c in raw) {
        final k = _chanKey(c), v = ChannelHealth.speed(c);
        if (v < (_speed[k] ?? 9)) _speed[k] = v;
        _place.putIfAbsent(k, () => _place.length);
      }
    }
    final (all, copies) = _dedupe(ViewPrefs.liveChannels(raw));
    final works = <String>{
      for (final c in all)
        if (copies[_chanKey(c)]!.any(ChannelHealth.playsHere)) _chanKey(c),
    };
    final groups = <String, int>{};
    for (final c in all) {
      for (final g in _catsOf(c)) {
        if (!hidden.contains(g)) groups[g] = (groups[g] ?? 0) + (works.contains(_chanKey(c)) ? 1 : 0);
      }
    }
    return _view = (all: all, copies: copies, works: works, groups: groups);
  }

  final Map<String, int> _best = {};
  final Map<String, LiveInfo> _info = {};
  (List<Channel>, Map<String, List<Channel>>) _dedupe(List<Channel> raw) {
    final grouped = <String, List<Channel>>{};
    for (final c in raw) {
      grouped.putIfAbsent(_chanKey(c), () => <Channel>[]).add(c);
    }
    final out = <Channel>[];
    // counted on the full channel list (kept between builds, so this runs once per list)
    final generic = genericLogos(_allChannels.isNotEmpty ? _allChannels : raw);
    for (final e in grouped.entries) {
      if (_deadKeys.contains(e.key) && !_favKeys.contains(e.key)) continue;
      // a copy that plays here and isn't slow, then the best picture (Full HD before HD before SD), then the quickest
      final list = [...e.value];
      if (list.length > 1) {
        list.sort((a, b) {
          final s = liveCopyStep(a) - liveCopyStep(b);
          if (s != 0) return s;
          final q = channelQuality(b.name).compareTo(channelQuality(a.name));
          return q != 0 ? q : ChannelHealth.speed(a) - ChannelHealth.speed(b);
        });
      }
      final step = liveCopyStep(list.first);
      final picked = _livePick[e.key] ?? list.firstWhere((x) => !liveLeadNum.hasMatch(x.name) && liveCopyStep(x) == step, orElse: () => list.first);
      // a playlist's stamp ("IPTV NETWORK" on every channel) is no logo: another copy's own logo, else the name
      final shown = withBestLogo(picked, list, generic);
      _tileLogo[e.key] = shown.logo;
      out.add(shown);
      _info[e.key] = liveInfoOfCopies(list);
      _best[e.key] = list.map((x) => channelQuality(x.name)).fold(1, (a, b) => a > b ? a : b);
    }
    // every list (each category, All): Bangladesh, India Bangla, the rest; inside each what answers quickest here (in steps),
    // then the best picture: 4K, Full HD, HD, then SD
    out.sort((a, b) {
      final bn = (_info[_chanKey(b)]?.region ?? 0).compareTo(_info[_chanKey(a)]?.region ?? 0);
      if (bn != 0) return bn;
      final v = (_speed[_chanKey(a)] ?? 3).compareTo(_speed[_chanKey(b)] ?? 3);
      if (v != 0) return v;
      final q = (_best[_chanKey(b)] ?? 2).compareTo(_best[_chanKey(a)] ?? 2);
      return q != 0 ? q : (_place[_chanKey(a)] ?? 1 << 30).compareTo(_place[_chanKey(b)] ?? 1 << 30);
    });
    return (out, grouped);
  }

  /// every category of a channel (all its copies together)
  List<String> _catsOf(Channel c) => (_info[_chanKey(c)] ?? liveInfo(c)).cats;

  Future<void> _probeSearch(Map<String, List<Channel>> grouped, List<Channel> hits) async {
    final seq = ++_probeSeq;
    final keys = hits.take(12).map(_chanKey).toList();
    for (var i = 0; i < keys.length; i += 4) {
      if (!mounted || seq != _probeSeq) return;
      final batch = keys.skip(i).take(4).toList();
      await Future.wait(batch.map((k) async {
        final variants = grouped[k] ?? const <Channel>[];
        if (variants.isEmpty) return;
        for (final v in variants.take(4)) {
          if (!mounted || seq != _probeSeq) return;
          if (await IspChannelProber.isActiveOnIsp(v)) {
            if (!mounted || seq != _probeSeq) return;
            if (_livePick[k]?.id != v.id) {
              setState(() {
                _livePick[k] = v;
                _changes++;
              });
            }
            return;
          }
        }
        // no answer while this line is down says nothing about the channel
        if (!await Engine.lineWorks()) return IspChannelProber.forget(variants);
        if (!mounted || seq != _probeSeq) return;
        if (_deadKeys.add(k)) setState(() => _changes++);
      }));
    }
  }

  @override
  void initState() {
    super.initState();
    _favKeys = (Engine.prefs.getStringList('live:favs') ?? const []).toSet();
    Engine.channels.addListener(_onChannelsReady);
    SyncEngine.liveFavsChanged.addListener(_onFavsSynced);
    Engine.channelLists.addListener(_sortIfAtTop);
    ChannelHealth.runs.addListener(_sortIfAtTop);
    AppState.tab.addListener(_onTab);
    if (Engine.channels.value.isEmpty) {
      unawaited(_refreshLiveNow());
    }
    _loadFootball();
    _fbT = Timer.periodic(const Duration(minutes: 2), (_) => _loadFootball());
  }

  bool _refreshingLive = false;

  Future<void> _refreshLiveNow() async {
    if (_refreshingLive) return;
    if (mounted) setState(() => _refreshingLive = true);
    try {
      await Engine.refreshChannels();
    } finally {
      if (mounted) setState(() => _refreshingLive = false);
    }
  }

  @override
  void dispose() {
    SyncEngine.liveFavsChanged.removeListener(_onFavsSynced);
    Engine.channelLists.removeListener(_sortIfAtTop);
    ChannelHealth.runs.removeListener(_sortIfAtTop);
    AppState.tab.removeListener(_onTab);
    _scroll.dispose();
    Engine.channels.removeListener(_onChannelsReady);
    _fbT?.cancel();
    super.dispose();
  }

  void _onChannelsReady() {
    if (Engine.channels.value.isNotEmpty) unawaited(_probeLiveMatches());
  }

  Future<void> _loadFootball() async {
    final res = await Future.wait([fetchFootballMatches(), fetchCricketMatches()]);
    if (!mounted) return;
    setState(() {
      if (res[0].isNotEmpty) fbMatches = res[0];
      if (res[1].isNotEmpty) crMatches = res[1];
    });
    unawaited(_probeLiveMatches());
  }

  Future<void> _probeLiveMatches() async {
    final ordered = [
      ...matches.where((m) => m.state == 'in'),
      ...[...fbMatches, ...crMatches].where((m) => m.state == 'in'),
    ];
    final seen = <String>{};
    final liveList = [
      for (final m in ordered)
        if (seen.add(m.id)) m,
    ].take(10).toList();
    if (liveList.isEmpty) return;
    final assigned = await ref.read(liveTvControllerProvider.notifier).resolveForLiveMatches(liveList);
    if (!mounted) return;
    setState(() => _activeChans.addAll(assigned));
  }

  Future<void> _watchMatch(FbMatch m, List<Channel> all) async {
    Channel? ch;
    if (_activeChans.containsKey(m.id)) {
      ch = _activeChans[m.id];
    } else {
      final liveList = [...fbMatches, ...crMatches].where((x) => x.state == 'in').take(10).toList();
      final assigned = await ref.read(liveTvControllerProvider.notifier).resolveForLiveMatches(liveList.isEmpty ? [m] : liveList);
      if (!mounted) return;
      setState(() => _activeChans.addAll(assigned));
      ch = _activeChans[m.id];
    }
    if (ch == null) {
      await showScoreOnlyMatchDialog(context, m);
      return;
    }
    toast(context, t('${m.home} vs ${m.away} — opening ${ch.name}', '${m.home} vs ${m.away} — ${ch.name} চালু হচ্ছে'));
    await _play(ch);
  }

  /// the logo its tile shows (taken from another copy of the channel when this one has only a stamp)
  final Map<String, String?> _tileLogo = {};
  String? _shownLogo(Channel c) => _tileLogo[_chanKey(c)];

  /// MX Player / VLC (Android) or a PC player (VLC, PotPlayer …) chosen in Settings: channels open there
  bool get _externalPlayer => (isAndroidApp && AppState.player != 'app') || ExternalPlayers.useExternal;

  /// Picking a channel plays it in the small player at the top; the list stays. Picking the channel that is
  /// already playing (OK twice on TV, a second tap on the phone) opens it full screen.
  Future<void> _play(Channel c) async {
    final external = _externalPlayer;
    if (external || (isAndroidApp && !AppState.tv && Engine.liveFullFirst)) return _openFull(c);
    if (_cur?.id == c.id) return _openFull(_curCopy ?? c);
    _curCopy = null;
    setState(() => _cur = c);
  }

  /// the big player, only when the viewer asks for it
  Future<void> _openFull(Channel c) async {
    if (_fullOpen) return;
    setState(() => _fullOpen = true);
    await WidgetsBinding.instance.endOfFrame; // the small player is gone before the big one starts
    if (!mounted) return;
    try {
      final url = await Engine.channelUrl(c);
      if (!mounted) return;
      PlayerScreen.lastLiveKey = null;
      await playFile(context, PlayItem(title: c.name, file: MediaFile(url: url, name: c.name, format: 'hls'), titleKey: 'live:${c.id}', live: true, liveGroup: group.isNotEmpty ? group : null));
    } finally {
      if (mounted) {
        // back from full screen: the small player goes on with the channel last watched there
        final k = PlayerScreen.lastLiveKey;
        final id = k != null && k.startsWith('live:') ? k.substring(5) : null;
        Channel? last;
        if (id != null) {
          for (final x in _allChannels) {
            if (x.id == id) {
              last = x;
              break;
            }
          }
        }
        final external = _externalPlayer;
        setState(() {
          _fullOpen = false;
          if (isAndroidApp && !AppState.tv && Engine.liveFullFirst) {
            _cur = null;
          } else if (!external) {
            _cur = last ?? c;
            _curCopy = null;
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveState = ref.watch(liveTvControllerProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, ViewPrefs.homeHidden, ViewPrefs.liveHidden]),
      builder: (context, _) {
        _allChannels = liveState.channels;
        final (:all, copies: groupedByKey, :works, :groups) = _list(liveState.channels);
        final names = groups.keys.toList()..sort((a, b) => liveCatRank(a) - liveCatRank(b));
        final searching = query.isNotEmpty;
        final favCount = all.where((c) => _favKeys.contains(_chanKey(c))).length;
        final list = searching
            ? searchByName<Channel>(all, (c) => c.name, query)
            : group.isEmpty || (group != '__fav__' && !groups.containsKey(group)) // the category you left has no channels now
                ? all
                : group == '__fav__'
                    ? all.where((c) => _favKeys.contains(_chanKey(c))).toList()
                    : all.where((c) => _catsOf(c).contains(group)).toList();
        return Scaffold(
          backgroundColor: bg,
          body: SafeArea(
            bottom: false,
            child: Column(children: [
              if (_cur != null && !_fullOpen)
                InlineLivePlayer(
                  channel: _cur!,
                  logo: realLogo(_cur!, genericLogos(_allChannels)) ?? _shownLogo(_cur!),
                  channelCount: works.isEmpty ? all.length : works.length,
                  onCopy: (c) => _curCopy = c,
                  onFullScreen: () => _openFull(_curCopy ?? _cur!),
                  onClose: () => setState(() => _cur = null),
                ),
              Expanded(
                child: CustomScrollView(controller: _scroll, slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text(t('Live TV', 'লাইভ টিভি'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                ),
              ),
              const SliverToBoxAdapter(child: StatusStrip()),
              SliverToBoxAdapter(child: LiveCheckStrip(works: works.length)),
              if (all.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_refreshingLive) ...[
                            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: brand)),
                            const SizedBox(height: 14),
                          ],
                          Text(
                            _refreshingLive
                                ? t('Checking Live TV servers on your internet…', 'আপনার ইন্টারনেটে লাইভ টিভি সার্ভার খোঁজা হচ্ছে…')
                                : t('No live TV server answered on this internet yet.', 'এই ইন্টারনেটে এখনো কোনো লাইভ টিভি সার্ভার পাওয়া যায়নি।'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white60),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _refreshingLive ? null : _refreshLiveNow,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(t('Refresh Live TV', 'লাইভ টিভি রিফ্রেশ করুন')),
                            style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                    child: ChannelSearchBar(
                      onChanged: (q) {
                        setState(() => query = q);
                        if (q.isNotEmpty) {
                          final hits = searchByName<Channel>(all, (c) => c.name, q);
                          unawaited(_probeSearch(groupedByKey, hits));
                        }
                      },
                      onSubmit: () {
                        final hit = searchByName<Channel>(all, (c) => c.name, query);
                        if (hit.isNotEmpty) _play(hit.first);
                      },
                      onSpoken: () {
                        final hit = searchByName<Channel>(all, (c) => c.name, query);
                        if (hit.isNotEmpty) _play(hit.first);
                      },
                    ),
                  ),
                ),
                if (searching && list.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(t('No channel sounds like that. Try another spelling or say it again.', 'এমন নামের চ্যানেল পাওয়া যায়নি। অন্য বানানে লিখুন বা আবার বলুন।'), style: const TextStyle(color: Colors.white60)),
                    ),
                  ),
                if (!searching && ViewPrefs.showsHome('live-matches') && (fbMatches.isNotEmpty || crMatches.isNotEmpty))
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          child: Row(children: [
                            for (final (key, en, bn) in [('football', '⚽ Football', '⚽ ফুটবল'), ('cricket', '🏏 Cricket', '🏏 ক্রিকেট')])
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => setState(() => sportTab = key),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(color: sportTab == key ? Colors.white : Colors.white12, borderRadius: BorderRadius.circular(16)),
                                    child: Text(t(en, bn), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: sportTab == key ? Colors.black : Colors.white70)),
                                  ),
                                ),
                              ),
                            if (matches.any((m) => m.state == 'in')) ...[
                              const SizedBox(width: 4),
                              Container(width: 8, height: 8, decoration: const BoxDecoration(color: brand, shape: BoxShape.circle)),
                            ],
                            const Spacer(),
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => FootballPage(initial: fbMatches, initialCricket: crMatches, initialSport: sportTab))),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                child: Text(t('See all →', 'সব দেখুন →'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF34D399))),
                              ),
                            ),
                          ]),
                        ),
                        SizedBox(
                          height: 118,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: matches.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 10),
                            itemBuilder: (_, i) {
                              final m = matches[i];
                              final probed = _activeChans.containsKey(m.id);
                              final activeCh = _activeChans[m.id];
                              return SizedBox(
                                width: 210,
                                child: Material(
                                  color: ink800,
                                  borderRadius: BorderRadius.circular(12),
                                  clipBehavior: Clip.antiAlias,
                                  child: Pressable(
                                    radius: 12,
                                    ringInside: true,
                                    onTap: () => _watchMatch(m, all),
                                    child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                        Row(children: [
                                          Expanded(child: Text(m.league, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white60, fontWeight: FontWeight.w700))),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: m.state == 'in' ? brand : Colors.white12, borderRadius: BorderRadius.circular(5)),
                                            child: Text(m.state == 'in' ? liveClockLabel(m.clock) : m.clock, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                                          ),
                                        ]),
                                        _TeamRow(name: m.home, logo: m.homeLogo, score: m.state == 'pre' ? '-' : m.homeScore),
                                        _TeamRow(name: m.away, logo: m.awayLogo, score: m.state == 'pre' ? '-' : m.awayScore),
                                        if (m.state == 'in')
                                          Row(children: [
                                            Icon(
                                              activeCh != null ? Icons.play_circle_filled_rounded : Icons.tv_off_rounded,
                                              size: 12,
                                              color: activeCh != null ? const Color(0xFF34D399) : Colors.white38,
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                activeCh != null
                                                    ? '${activeCh.name}${channelHostLabel(activeCh.url).isNotEmpty ? ' · ${channelHostLabel(activeCh.url)}' : ''}'
                                                    : probed
                                                        ? t('Score only (no active ISP channel)', 'শুধু স্কোর (ISP-তে চ্যানেল নেই)')
                                                        : t('Checking ISP channel…', 'ISP চ্যানেল যাচাই হচ্ছে…'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: activeCh != null ? const Color(0xFF34D399) : Colors.white54,
                                                ),
                                              ),
                                            ),
                                          ]),
                                      ]),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ]),
                    ),
                  ),
                if (!searching)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 54,
                    // room above for the count badges
                    child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 11, 16, 6), children: [
                      for (final g in ['', '__fav__', ...names])
                        Padding(
                          padding: const EdgeInsets.only(right: 17),
                          child: LiveCatChip(
                            id: g,
                            count: g.isEmpty ? works.length : g == '__fav__' ? favCount : groups[g]!,
                            on: group == g,
                            light: true,
                            onTap: () => setState(() {
                              group = g;
                              _sortDue = true;
                            }),
                          ),
                        ),
                    ]),
                  ),
                ),
                if (!searching && group == '__fav__' && list.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: ink800,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Text(
                          t(
                            'No favourite channels yet — tap the ♥ icon on any channel (or long-press on TV) to add it here.',
                            'এখনো কোনো পছন্দের চ্যানেল নেই — যেকোনো চ্যানেলের ♥ আইকনে ট্যাপ করে (বা TV-তে লং-প্রেস করে) এখানে যোগ করুন।',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, height: 1.45),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    sliver: SliverGrid(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 120, childAspectRatio: 0.9, crossAxisSpacing: 10, mainAxisSpacing: 10),
                      delegate: SliverChildBuilderDelegate(
                        (_, i) => _ChannelTile(
                          c: list[i],
                          isFav: _favKeys.contains(_chanKey(list[i])),
                          sure: works.isEmpty || works.contains(_chanKey(list[i])),
                          playing: !_fullOpen && _cur?.id == list[i].id,
                          onTap: () => _play(list[i]),
                          onToggleFav: () => _toggleFav(list[i]),
                        ),
                        childCount: list.length,
                      ),
                    ),
                  ),
              ],
            ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

typedef _LiveList = ({List<Channel> all, Map<String, List<Channel>> copies, Set<String> works, Map<String, int> groups});

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({required this.c, required this.onTap, required this.isFav, required this.onToggleFav, this.playing = false, this.sure = true});
  final Channel c;

  /// checked: it plays here. Not yet checked ones are dimmed.
  final bool sure;
  /// now in the small player at the top
  final bool playing;
  final VoidCallback onTap;
  final bool isFav;
  final VoidCallback onToggleFav;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: ink800,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: playing ? const BorderSide(color: brand, width: 2) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(fit: StackFit.expand, children: [
        InkWell(
          onTap: onTap,
          onLongPress: onToggleFav,
          child: Opacity(
            opacity: sure ? 1 : 0.45,
              child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(children: [
                Expanded(
                  child: c.logo == null
                      ? _NameLogo(name: c.name)
                      : CachedNetworkImage(imageUrl: c.logo!, fit: BoxFit.contain, errorWidget: (_, __, ___) => const Icon(Icons.live_tv_rounded, size: 36, color: Colors.white38)),
                ),
                const SizedBox(height: 6),
                Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
        if (!AppState.tv || isFav)
          Positioned(
            top: 4,
            right: 4,
            child: MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: AppState.tv ? null : onToggleFav,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: isFav ? const Color(0xFFE11D48) : Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  size: 13.5,
                  color: Colors.white,
                ),
              ),
            )),
          ),
      ]),
    );
  }
}


class _TeamRow extends StatelessWidget {
  const _TeamRow({required this.name, required this.logo, required this.score});
  final String name, logo, score;
  @override
  Widget build(BuildContext context) => Row(children: [
        teamLogoBadge(logo, name, size: 16),
        const SizedBox(width: 6),
        Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
        const SizedBox(width: 8),
        Text(score, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
      ]);
}


/// How many channels play on this internet: counts up while the background check runs, the final number after it.
class LiveCheckStrip extends StatelessWidget {
  const LiveCheckStrip({super.key, required this.works});
  final int works;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<(int, int)?>(
        valueListenable: ChannelHealth.progress,
        builder: (_, p, __) => ValueListenableBuilder<bool>(valueListenable: ChannelHealth.paused, builder: (_, wait, __) {
          const green = TextStyle(fontSize: 12.5, color: Color(0xFF34D399), fontWeight: FontWeight.w600);
          final found = t('$works channels play on your internet', 'আপনার ইন্টারনেটে ${bnNum(works)}টি চ্যানেল চলে');
          if (p == null || p.$2 == 0) {
            if (works == 0) return const SizedBox.shrink();
            return Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 2), child: Text('✓ $found', style: green));
          }
          final (done, total) = p;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(
                TextSpan(text: found, style: green, children: [
                  TextSpan(
                    text: wait
                        ? t(' · the check waits while you watch ($done / $total)', ' · দেখার সময় চেক থেমে আছে (${bnNum(done)} / ${bnNum(total)})')
                        : t(' · checking $done / $total', ' · চেক চলছে ${bnNum(done)} / ${bnNum(total)}'),
                    style: const TextStyle(color: Colors.white60),
                  ),
                ]),
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: total == 0 ? null : done / total, minHeight: 3, backgroundColor: Colors.white12, color: AppTheme.accent),
              ),
            ]),
          );
        }),
      );
}

/// a channel with no logo of its own: its name, big and clear, on a tinted tile (like Normal Janala)
class _NameLogo extends StatelessWidget {
  const _NameLogo({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) {
    final n = tileName(name);
    // a steady colour per channel, so tiles are told apart at a glance
    final hue = (n.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0xffff) % 360).toDouble();
    return Container(
      width: double.infinity,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [HSLColor.fromAHSL(1, hue, 0.45, 0.30).toColor(), HSLColor.fromAHSL(1, (hue + 40) % 360, 0.45, 0.18).toColor()],
        ),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.live_tv_rounded, size: 18, color: Colors.white60),
        const SizedBox(height: 4),
        Text(n, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, height: 1.15)),
      ]),
    );
  }
}
