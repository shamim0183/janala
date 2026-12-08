/// Live TV: channels from the live servers that work on this internet, grouped by category.
library;

import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart' hide Title;

import '../core/chan_match.dart';
import '../core/types.dart';
import '../engine/engine.dart';
import 'app.dart';
import 'channel_search.dart';
import 'player.dart';
import 'widgets.dart';

class _FbMatch {
  final String id, league, code, home, away, homeLogo, awayLogo, homeScore, awayScore, state, clock;
  const _FbMatch({
    required this.id,
    required this.league,
    required this.code,
    required this.home,
    required this.away,
    required this.homeLogo,
    required this.awayLogo,
    required this.homeScore,
    required this.awayScore,
    required this.state,
    required this.clock,
  });
  factory _FbMatch.fromJson(Map j) => _FbMatch(
        id: '${j['id'] ?? ''}',
        league: '${j['league'] ?? ''}',
        code: '${j['code'] ?? ''}',
        home: '${j['home'] ?? ''}',
        away: '${j['away'] ?? ''}',
        homeLogo: '${j['homeLogo'] ?? ''}',
        awayLogo: '${j['awayLogo'] ?? ''}',
        homeScore: '${j['homeScore'] ?? '0'}',
        awayScore: '${j['awayScore'] ?? '0'}',
        state: '${j['state'] ?? 'pre'}',
        clock: '${j['clock'] ?? ''}',
      );
}

const _leagueChans = {
  'eng.1': ['star sports select 1', 'star sports select 2', 'star sports select', 'star sports 1', 'bein sports', 't sports'],
  'uefa.champions': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'uefa.europa': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'esp.1': ['t sports', 'sports 18', 'bein sports', 'sony sports', 'star sports'],
  'ita.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'ger.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'fra.1': ['bein sports', 'sports 18', 'sony sports', 't sports', 'star sports'],
};
final _sportRe = RegExp(r'\b(sport|sports|espn|bein|tsport|t sport|sony ten|star sport|ptv sport|a sport|gtv|gazi|football|soccer|willow|eurosport)\b', caseSensitive: false);

Channel? _pickFootballChannel(_FbMatch m, List<Channel> all) {
  final prefs = _leagueChans[m.code] ?? const ['t sports', 'sony sports', 'star sports', 'bein sports'];
  for (final kw in prefs) {
    for (final c in all) {
      if (c.name.toLowerCase().contains(kw)) return c;
    }
  }
  for (final c in all) {
    if (_sportRe.hasMatch('${c.name} ${c.category ?? ''}')) return c;
  }
  return null;
}

class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  String group = '';
  List<String> query = const [];
  List<_FbMatch> matches = const [];
  Timer? _fbT;

  @override
  void initState() {
    super.initState();
    _loadFootball();
    _fbT = Timer.periodic(const Duration(minutes: 2), (_) => _loadFootball());
  }

  @override
  void dispose() {
    _fbT?.cancel();
    super.dispose();
  }

  Future<void> _loadFootball() async {
    try {
      final r = await http.get(dirUri('/v1/football')).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200 || !mounted) return;
      final list = ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['matches'] as List? ?? const []).whereType<Map>().map(_FbMatch.fromJson).toList();
      if (mounted) setState(() => matches = list);
    } catch (_) {}
  }

  Future<void> _watchMatch(_FbMatch m, List<Channel> all) async {
    final ch = _pickFootballChannel(m, all);
    if (ch == null) {
      toast(context, t('No live sports channel reachable on this internet', 'এই ইন্টারনেটে কোনো লাইভ স্পোর্টস চ্যানেল চালু নেই'));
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
        final names = groups.keys.toList()..sort((a, b) => groups[b]!.compareTo(groups[a]!));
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
                if (!searching && matches.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          child: Row(children: [
                            Text(t('⚽ Live Football', '⚽ লাইভ ফুটবল'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white70)),
                            if (matches.any((m) => m.state == 'in')) ...[
                              const SizedBox(width: 8),
                              Container(width: 8, height: 8, decoration: const BoxDecoration(color: brand, shape: BoxShape.circle)),
                            ],
                          ]),
                        ),
                        SizedBox(
                          height: 102,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: matches.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 10),
                            itemBuilder: (_, i) {
                              final m = matches[i];
                              return SizedBox(
                                width: 205,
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
                                            child: Text(m.state == 'in' ? 'LIVE ${m.clock}' : m.clock, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                                          ),
                                        ]),
                                        _TeamRow(name: m.home, logo: m.homeLogo, score: m.state == 'pre' ? '-' : m.homeScore),
                                        _TeamRow(name: m.away, logo: m.awayLogo, score: m.state == 'pre' ? '-' : m.awayScore),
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
        if (logo.isNotEmpty) ...[
          CachedNetworkImage(imageUrl: logo, width: 16, height: 16, fit: BoxFit.contain, errorWidget: (_, __, ___) => const SizedBox(width: 16, height: 16)),
          const SizedBox(width: 6),
        ],
        Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
        const SizedBox(width: 8),
        Text(score, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
      ]);
}
