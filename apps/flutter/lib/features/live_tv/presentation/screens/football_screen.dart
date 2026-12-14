/// Full-screen Live Football schedule & scores (grouped by BD date, league pills, Watch Live & Notify).
library;

import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../../../core/types.dart';
import '../../../../engine/engine.dart';
import '../../data/isp_channel_prober.dart';
import '../../domain/isp_channel_probe.dart';
import '../score_only_dialog.dart';
import '../../../../ui/app.dart';
import '../../../playback/presentation/screens/player_screen.dart';

class FbMatch {
  final String id, league, code, home, away, homeLogo, awayLogo, homeScore, awayScore, state, clock, start;
  const FbMatch({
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
    required this.start,
  });
  factory FbMatch.fromJson(Map j) => FbMatch(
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
        start: '${j['start'] ?? ''}',
      );

  DateTime? get bdTime {
    final dt = DateTime.tryParse(start);
    return dt?.toUtc().add(const Duration(hours: 6));
  }
}

const _leagueChans = {
  'eng.1': ['star sports select 1', 'star sports select 2', 'star sports select', 'star sports 1', 'bein sports', 't sports'],
  'uefa.champions': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'uefa.europa': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'esp.1': ['t sports', 'sports 18', 'bein sports', 'sony sports', 'star sports'],
  'ita.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'ger.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'fra.1': ['bein sports', 'sports 18', 'sony sports', 't sports', 'star sports'],
  'cricket': ['t sports', 'gazi tv', 'gtv', 'star sports 1', 'star sports 2', 'star sports', 'sony sports', 'ptv sports', 'a sports', 'willow'],
};
final _sportRe = RegExp(r'\b(sport|sports|espn|bein|tsport|t sport|sony ten|star sport|ptv sport|a sport|gtv|gazi|football|soccer|willow|eurosport)\b', caseSensitive: false);

Channel? pickFootballChannel(FbMatch m, List<Channel> all) {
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

Future<List<FbMatch>> _fetchSport(String path) async {
  try {
    final r = await http.get(dirUri(path)).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) return const [];
    return ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['matches'] as List? ?? const []).whereType<Map>().map(FbMatch.fromJson).toList();
  } catch (_) {
    return const [];
  }
}

Future<List<FbMatch>> fetchFootballMatches() => _fetchSport('/v1/football');
Future<List<FbMatch>> fetchCricketMatches() => _fetchSport('/v1/cricket');

String liveClockLabel(String clock) {
  final c = clock.trim();
  return c.isEmpty || c.toLowerCase() == 'live' ? 'LIVE NOW' : 'LIVE $c';
}

Widget teamLogoBadge(String logo, String name, {double size = 16}) {
  Widget fallback() {
    final abbr = name.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final txt = abbr.length >= 2 ? abbr.substring(0, 2).toUpperCase() : (abbr.isNotEmpty ? abbr.toUpperCase() : '•');
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: Colors.white12, shape: BoxShape.circle),
      child: Text(txt, style: TextStyle(fontSize: size * 0.48, fontWeight: FontWeight.w900, color: Colors.white70)),
    );
  }
  if (logo.isEmpty) return fallback();
  return CachedNetworkImage(imageUrl: logo, width: size, height: size, fit: BoxFit.contain, memCacheWidth: 128, errorWidget: (_, __, ___) => fallback());
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _dateHeader(DateTime? bd) {
  if (bd == null) return t('Upcoming', 'আসন্ন');
  final now = DateTime.now().toUtc().add(const Duration(hours: 6));
  if (bd.year == now.year && bd.month == now.month && bd.day == now.day) return t('Today', 'আজ');
  return '${bd.day} ${_months[bd.month - 1]} (${_days[bd.weekday - 1]})';
}

String _hhmm(DateTime? bd) {
  if (bd == null) return '--:--';
  return '${bd.hour.toString().padLeft(2, '0')}:${bd.minute.toString().padLeft(2, '0')}';
}

class FootballPage extends StatefulWidget {
  const FootballPage({super.key, this.initial = const [], this.initialCricket = const [], this.initialSport = 'football'});
  final List<FbMatch> initial;
  final List<FbMatch> initialCricket;
  final String initialSport;
  @override
  State<FootballPage> createState() => _FootballPageState();
}

class _FootballPageState extends State<FootballPage> {
  late List<FbMatch> fbMatches = widget.initial;
  late List<FbMatch> crMatches = widget.initialCricket;
  late String sport = widget.initialSport;
  List<FbMatch> get matches => sport == 'cricket' ? crMatches : fbMatches;
  String league = '';
  bool loading = false;
  final Map<String, Channel?> _activeChans = {};
  late Set<String> notified = (Engine.prefs.getStringList('fb-notify') ?? const []).toSet();
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _refresh();
    _t = Timer.periodic(const Duration(minutes: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => loading = true);
    final res = await Future.wait([fetchFootballMatches(), fetchCricketMatches()]);
    if (!mounted) return;
    setState(() {
      if (res[0].isNotEmpty) fbMatches = res[0];
      if (res[1].isNotEmpty) crMatches = res[1];
      loading = false;
    });
    unawaited(_probeLive());
    // In-app reminder if a notified match just went LIVE
    for (final m in [...fbMatches, ...crMatches]) {
      if (m.state == 'in' && notified.contains(m.id)) {
        toast(context, t('LIVE now: ${m.home} vs ${m.away}', 'এখন লাইভ: ${m.home} vs ${m.away}'));
        notified.remove(m.id);
        Engine.prefs.setStringList('fb-notify', notified.toList());
        break;
      }
    }
  }

  static const _ch = MethodChannel('net.janala.next/update');

  void _toggleNotify(FbMatch m) {
    final added = notified.add(m.id);
    if (!added) notified.remove(m.id);
    setState(() {});
    Engine.prefs.setStringList('fb-notify', notified.toList());
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (!added) {
      if (android) _ch.invokeMethod('cancelMatch', {'id': m.id}).catchError((_) => null);
      toast(context, t('Reminder removed', 'রিমাইন্ডার সরানো হয়েছে'));
      return;
    }
    final kick = DateTime.tryParse(m.start)?.millisecondsSinceEpoch ?? 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final atMs = kick > 0 ? (kick - 5 * 60 * 1000 > nowMs + 10000 ? kick - 5 * 60 * 1000 : nowMs + 10000) : 0;
    if (android && atMs > 0) {
      _ch.invokeMethod('scheduleMatch', {
        'id': m.id,
        'title': '${m.code == 'cricket' ? '🏏' : '⚽'} ${m.home} vs ${m.away}',
        'body': t('${m.league} · Kickoff soon — tap to watch live', '${m.league} · খেলা শুরু হচ্ছে, জানালায় লাইভ দেখুন'),
        'atMs': atMs,
      }).catchError((_) => null);
      toast(context, t('Notification set — alerts 5 min before kickoff', 'নোটিফিকেশন সেট হয়েছে — খেলা শুরুর ৫ মিনিট আগে জানাবে'));
    } else {
      toast(context, t('Reminder saved', 'রিমাইন্ডার সেভ হয়েছে'));
    }
  }

  Future<void> _probeLive() async {
    final channels = Engine.channels.value;
    if (channels.isEmpty) return;
    final liveList = [...fbMatches, ...crMatches].where((x) => x.state == 'in').take(20).toList();
    if (liveList.isEmpty) return;
    final assigned = await IspChannelProber.resolveExclusiveActiveChannels(liveList, channels);
    if (!mounted) return;
    setState(() => _activeChans.addAll(assigned));
  }

  Future<void> _watch(FbMatch m) async {
    Channel? ch;
    if (_activeChans.containsKey(m.id)) {
      ch = _activeChans[m.id];
    } else {
      final liveList = [...fbMatches, ...crMatches].where((x) => x.state == 'in').take(20).toList();
      final assigned = await IspChannelProber.resolveExclusiveActiveChannels(
        liveList.any((x) => x.id == m.id) ? liveList : [m],
        Engine.channels.value,
      );
      if (!mounted) return;
      setState(() => _activeChans.addAll(assigned));
      ch = assigned[m.id];
    }
    if (ch == null) {
      await showScoreOnlyMatchDialog(context, m);
      return;
    }
    toast(context, t('${m.home} vs ${m.away} — opening ${ch.name}', '${m.home} vs ${m.away} — ${ch.name} চালু হচ্ছে'));
    final url = await Engine.channelUrl(ch);
    if (!mounted) return;
    await playFile(context, PlayItem(title: ch.name, file: MediaFile(url: url, name: ch.name, format: 'hls'), titleKey: 'live:${ch.id}', live: true));
  }

  @override
  Widget build(BuildContext context) {
    final leagues = <String>[];
    for (final m in matches) {
      if (m.league.isNotEmpty && !leagues.contains(m.league)) leagues.add(m.league);
    }
    final filtered = league.isEmpty ? matches : matches.where((m) => m.league == league).toList();
    // Group by date label (LIVE matches go under "Live Now")
    final sections = <(String, List<FbMatch>)>[];
    final byKey = <String, List<FbMatch>>{};
    for (final m in filtered) {
      final key = m.state == 'in' ? t('Live Now', 'এখন চলছে') : _dateHeader(m.bdTime);
      byKey.putIfAbsent(key, () {
        final l = <FbMatch>[];
        sections.add((key, l));
        return l;
      }).add(m);
    }

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (key, en, bn) in [('football', 'Football', 'ফুটবল'), ('cricket', 'Cricket', 'ক্রিকেট')])
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() {
                  sport = key;
                  league = '';
                }),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t(en, bn), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: sport == key ? Colors.white : Colors.white54)),
                  Container(
                    margin: const EdgeInsets.only(top: 3),
                    width: sport == key ? 32 : 0,
                    height: 2.5,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2)),
                  ),
                ]),
              ),
            ),
        ]),
        actions: [
          IconButton(
            tooltip: t('Refresh scores', 'স্কোর রিফ্রেশ করুন'),
            onPressed: loading ? null : _refresh,
            icon: loading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70))
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.small(
        backgroundColor: const Color(0xFF1F2A30),
        foregroundColor: const Color(0xFF34D399),
        onPressed: loading ? null : _refresh,
        child: const Icon(Icons.refresh_rounded),
      ),
      body: Column(children: [
        if (leagues.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              children: [
                for (final lg in ['', ...leagues])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(lg.isEmpty ? t('All', 'সব') : lg),
                      selected: league == lg,
                      onSelected: (_) => setState(() => league = lg),
                      selectedColor: Colors.white,
                      labelStyle: TextStyle(color: league == lg ? Colors.black : Colors.white, fontWeight: FontWeight.w700),
                      backgroundColor: ink800,
                      side: BorderSide.none,
                      showCheckmark: false,
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: filtered.isEmpty
              ? Center(child: Text(loading ? t('Loading matches…', 'ম্যাচ লোড হচ্ছে…') : t('No matches right now.', 'এই মুহূর্তে কোনো ম্যাচ নেই।'), style: const TextStyle(color: Colors.white60)))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 80),
                  children: [
                    for (final (hdr, list) in sections) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                        child: Text(hdr, style: const TextStyle(color: Colors.white60, fontSize: 13.5, fontWeight: FontWeight.w700)),
                      ),
                      for (final m in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _MatchRowCard(
                            m: m,
                            notified: notified.contains(m.id),
                            activeCh: _activeChans[m.id],
                            probed: _activeChans.containsKey(m.id),
                            onWatch: () => _watch(m),
                            onNotify: () => _toggleNotify(m),
                          ),
                        ),
                    ],
                  ],
                ),
        ),
      ]),
    );
  }
}

class _MatchRowCard extends StatelessWidget {
  const _MatchRowCard({
    required this.m,
    required this.notified,
    required this.activeCh,
    required this.probed,
    required this.onWatch,
    required this.onNotify,
  });
  final FbMatch m;
  final bool notified;
  final Channel? activeCh;
  final bool probed;
  final VoidCallback onWatch, onNotify;

  @override
  Widget build(BuildContext context) {
    final isLive = m.state == 'in';
    final isPre = m.state == 'pre';
    final host = activeCh != null ? channelHostLabel(activeCh!.url) : '';
    return Material(
      color: ink800,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onWatch,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(children: [
            SizedBox(
              width: 54,
              child: isLive
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(4)),
                        child: const Text('LIVE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(height: 3),
                      Text(m.clock.trim().toLowerCase() == 'live' ? 'NOW' : m.clock, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFF87171))),
                    ])
                  : Text(isPre ? _hhmm(m.bdTime) : 'FT', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white70)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _TeamLine(name: m.home, logo: m.homeLogo, score: isPre ? '' : m.homeScore),
                const SizedBox(height: 6),
                _TeamLine(name: m.away, logo: m.awayLogo, score: isPre ? '' : m.awayScore),
                if (isLive) ...[
                  const SizedBox(height: 5),
                  Text(
                    activeCh != null
                        ? '▶ ${activeCh!.name}${host.isNotEmpty ? ' · $host' : ''}'
                        : probed
                            ? t('Score only (no active ISP channel)', 'শুধু স্কোর (ISP-তে চালু চ্যানেল নেই)')
                            : t('Checking ISP channel…', 'ISP চ্যানেল যাচাই হচ্ছে…'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: activeCh != null ? const Color(0xFF34D399) : Colors.white54,
                    ),
                  ),
                ],
              ]),
            ),
            Container(width: 1, height: 34, color: Colors.white12, margin: const EdgeInsets.symmetric(horizontal: 10)),
            if (isLive)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: activeCh != null ? const Color(0xFF059669) : probed ? Colors.white12 : brand,
                  foregroundColor: activeCh != null || !probed ? Colors.white : Colors.white60,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: Size.zero,
                ),
                onPressed: onWatch,
                child: Text(
                  activeCh != null ? t('Watch', 'দেখুন') : probed ? t('Score', 'স্কোর') : t('Watch', 'দেখুন'),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              )
            else if (isPre)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onNotify,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: notified ? const Color(0xFF065F46) : const Color(0xFF134E4A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(notified ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 15, color: const Color(0xFF34D399)),
                    const SizedBox(width: 4),
                    Text(notified ? t('Saved', 'সেভ') : t('Notify', 'জানাও'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF34D399))),
                  ]),
                ),
              )
            else
              Text(m.league, style: const TextStyle(fontSize: 11, color: Colors.white38)),
          ]),
        ),
      ),
    );
  }
}

class _TeamLine extends StatelessWidget {
  const _TeamLine({required this.name, required this.logo, required this.score});
  final String name, logo, score;
  @override
  Widget build(BuildContext context) => Row(children: [
        teamLogoBadge(logo, name, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
        if (score.isNotEmpty) ...[
          const SizedBox(width: 6),
          Flexible(child: Text(score, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900))),
        ],
      ]);
}
