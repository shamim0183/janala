/// Live TV: channels from the live servers that work on this internet, grouped by category.
library;

import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;

import '../core/chan_match.dart';
import '../core/types.dart';
import '../engine/engine.dart';
import '../features/live_tv/data/isp_channel_prober.dart';
import '../features/live_tv/domain/isp_channel_probe.dart';
import 'app.dart';
import 'channel_search.dart';
import 'football.dart';
import 'player.dart';
import 'widgets.dart';

class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  String group = '';
  List<String> query = const [];
  List<FbMatch> fbMatches = const [];
  List<FbMatch> crMatches = const [];
  String sportTab = 'football';
  List<FbMatch> get matches => sportTab == 'cricket' ? crMatches : fbMatches;
  final Map<String, Channel?> _activeChans = {};
  Timer? _fbT;

  @override
  void initState() {
    super.initState();
    Engine.channels.addListener(_onChannelsReady);
    _loadFootball();
    _fbT = Timer.periodic(const Duration(minutes: 2), (_) => _loadFootball());
  }

  @override
  void dispose() {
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
    final all = Engine.channels.value;
    if (all.isEmpty) return;
    final ordered = [
      ...matches.where((m) => m.state == 'in'),
      ...[...fbMatches, ...crMatches].where((m) => m.state == 'in'),
    ];
    final seen = <String>{};
    final liveList = [
      for (final m in ordered)
        if (seen.add(m.id) && !_activeChans.containsKey(m.id)) m,
    ].take(10).toList();
    if (liveList.isEmpty) return;
    await Future.wait(liveList.map((m) async {
      final ch = await IspChannelProber.resolveActiveChannel(m, all);
      if (!mounted) return;
      setState(() => _activeChans[m.id] = ch);
    }));
  }

  Future<void> _watchMatch(FbMatch m, List<Channel> all) async {
    final ch = _activeChans.containsKey(m.id)
        ? _activeChans[m.id]
        : await IspChannelProber.resolveActiveChannel(m, all);
    if (!mounted) return;
    if (!_activeChans.containsKey(m.id)) {
      setState(() => _activeChans[m.id] = ch);
    }
    if (ch == null) {
      toast(context, t('No active sports channel on your ISP right now', 'আপনার এই ইন্টারনেটে এখন কোনো অ্যাক্টিভ স্পোর্টস চ্যানেল নেই'));
      return;
    }
    toast(context, t('${m.home} vs ${m.away} — opening ${ch.name}', '${m.home} vs ${m.away} — ${ch.name} চালু হচ্ছে'));
    await _play(ch);
  }

  Future<void> _play(Channel c) async {
    final url = await Engine.channelUrl(c);
    if (!mounted) return;
    await playFile(context, PlayItem(title: c.name, file: MediaFile(url: url, name: c.name, format: 'hls'), titleKey: 'live:${c.id}', live: true));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Engine.channels, AppState.lang]),
      builder: (context, _) {
        final all = Engine.channels.value;
        final groups = <String, int>{};
        for (final c in all) {
          final g = c.category?.trim().isNotEmpty == true ? c.category!.trim() : t('Other', 'অন্যান্য');
          groups[g] = (groups[g] ?? 0) + 1;
        }
        const catOrder = ['sport', 'bangla', 'news', 'entertain', 'movie', 'hindi', 'english', 'kid', 'music', 'docu', 'islam'];
        int catRank(String n) {
          final l = n.toLowerCase();
          final idx = catOrder.indexWhere((k) => l.contains(k));
          return idx >= 0 ? idx : 50;
        }
        final names = groups.keys.toList()..sort((a, b) {
          final r = catRank(a).compareTo(catRank(b));
          return r != 0 ? r : groups[b]!.compareTo(groups[a]!);
        });
        final searching = query.isNotEmpty;
        final list = searching ? searchByName<Channel>(all, (c) => c.name, query) : group.isEmpty ? all : all.where((c) => (c.category?.trim() ?? '') == group || (group == t('Other', 'অন্যান্য') && (c.category?.trim().isEmpty ?? true))).toList();
        return Scaffold(
          backgroundColor: bg,
          body: SafeArea(
            bottom: false,
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text(t('Live TV', 'লাইভ টিভি'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                ),
              ),
              const SliverToBoxAdapter(child: StatusStrip()),
              if (all.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(t('No live TV server answered on this internet yet.', 'এই ইন্টারনেটে এখনো কোনো লাইভ টিভি সার্ভার পাওয়া যায়নি।'),
                          textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                    child: ChannelSearchBar(
                      onChanged: (q) => setState(() => query = q),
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
                if (!searching && (fbMatches.isNotEmpty || crMatches.isNotEmpty))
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
                    height: 46,
                    child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), children: [
                      for (final g in ['', ...names])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(g.isEmpty ? t('All (${all.length})', 'সব (${bnNum(all.length)})') : g),
                            selected: group == g,
                            onSelected: (_) => setState(() => group = g),
                            selectedColor: Colors.white,
                            labelStyle: TextStyle(color: group == g ? Colors.black : Colors.white, fontWeight: FontWeight.w600),
                            backgroundColor: ink700,
                            side: BorderSide.none,
                            showCheckmark: false,
                          ),
                        ),
                    ]),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 120, childAspectRatio: 0.9, crossAxisSpacing: 10, mainAxisSpacing: 10),
                    delegate: SliverChildBuilderDelegate((_, i) => _ChannelTile(c: list[i], onTap: () => _play(list[i])), childCount: list.length),
                  ),
                ),
              ],
            ]),
          ),
        );
      },
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({required this.c, required this.onTap});
  final Channel c;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: ink800,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Expanded(
              child: c.logo == null
                  ? const Icon(Icons.live_tv_rounded, size: 36, color: Colors.white38)
                  : CachedNetworkImage(imageUrl: c.logo!, fit: BoxFit.contain, errorWidget: (_, __, ___) => const Icon(Icons.live_tv_rounded, size: 36, color: Colors.white38)),
            ),
            const SizedBox(height: 6),
            Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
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
