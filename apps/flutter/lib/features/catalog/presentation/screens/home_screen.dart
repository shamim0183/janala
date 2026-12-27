/// Home: a big featured title, then rows — Continue watching, Watch later, Favourites,
/// Trending, New movies, New series and every category.
library;

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/catalog.dart';
import '../../../../core/types.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/new_episodes.dart';
import '../providers/catalog_providers.dart';
import '../../../live_tv/data/isp_channel_prober.dart';
import '../../../live_tv/domain/isp_channel_probe.dart';
import '../../../live_tv/presentation/score_only_dialog.dart';
import '../../../../ui/app.dart';
import 'browse_screen.dart';
import '../../../../ui/view_prefs.dart';
import '../../../settings/presentation/screens/customize_screen.dart';
import '../../../live_tv/presentation/screens/football_screen.dart';
import '../../../playback/presentation/providers/playback_providers.dart';
import '../../../playback/presentation/screens/player_screen.dart';
import '../../../sync/presentation/widgets/sync_widgets.dart';
import '../../../settings/presentation/widgets/share_janala.dart';
import '../../../downloads/presentation/widgets/download_button.dart';
import '../../../../ui/widgets.dart';
import '../../../local/data/local_videos.dart';
import '../../../local/presentation/screens/local_videos_screen.dart';
import '../../../local/presentation/widgets/my_videos_home.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogState = ref.watch(catalogControllerProvider);
    final playbackState = ref.watch(playbackControllerProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current, ViewPrefs.homeHidden, ViewPrefs.homeOrder, NewEpisodes.all]),
      builder: (context, _) {
        final cat = catalogState.titles;
        // the user's own Home: rows they switched off in "Customize Home" are left out
        // …and in the order the user set there (e.g. Korean first)
        final built = buildRows(cat, continueKeys: playbackState.continueKeys, lists: [
          ('new-episodes', 'New episodes', 'নতুন পর্ব', NewEpisodes.keys(playbackState.favouriteKeys)),
          ('later', 'Watch later', 'পরে দেখব', playbackState.watchLaterKeys),
          ('fav', 'Favourites', 'পছন্দের', playbackState.favouriteKeys),
        ]);
        // tell Customize which rows have something in them (after this frame: never notify during build)
        final filled = {for (final s in built) if (s.items.isNotEmpty) s.id};
        WidgetsBinding.instance.addPostFrameCallback((_) => ViewPrefs.reportHomeFilled(filled));
        final shelves = sortByOrder<Shelf>(
          built.where((s) => ViewPrefs.showsHome(s.id)).toList(),
          (s) => s.id,
          ViewPrefs.orderedIds(homeRowIds()),
        );
        final hero = ViewPrefs.showsHome('hero') ? _pickHero(cat) : null;
        return RefreshIndicator(
          color: AppTheme.accent,
          onRefresh: () => ref.read(catalogControllerProvider.notifier).refresh(force: true),
          child: CustomScrollView(slivers: [
            SliverAppBar(
              floating: true,
              backgroundColor: AppTheme.surfaceBg.withValues(alpha: 0.92),
              surfaceTintColor: Colors.transparent,
              titleSpacing: MediaQuery.sizeOf(context).width < 430 ? 12 : 16,
              // wide windows already show the logo in the side menu: no second one here
              title: MediaQuery.sizeOf(context).width >= 900
                  ? const SupporterBadge(compact: true)
                  : Builder(builder: (ctx) {
                      final narrow = MediaQuery.sizeOf(ctx).width < 430;
                      return Row(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset('assets/icon.png', width: narrow ? 26 : 30, height: narrow ? 26 : 30),
                        ),
                        SizedBox(width: narrow ? 7 : 10),
                        Flexible(
                          child: Text(
                            t('Janala', 'জানালা'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: narrow ? 19 : 22),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const SupporterBadge(compact: true),
                      ]);
                    }),
              actions: [
                IconButton(
                  tooltip: t('Share Janala', 'জানালা শেয়ার করুন'),
                  icon: const Icon(Icons.share_rounded, size: 21),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: () => ShareJanala.show(context),
                ),
                const DownloadsAppBarAction(),
                // My videos: the viewer's own files (movies, camera / WhatsApp videos)
                if (LocalVideos.canPick)
                  IconButton(
                    tooltip: t('My videos (files on this device)', 'আমার ভিডিও (এই ডিভাইসের ফাইল)'),
                    icon: const Icon(Icons.video_file_outlined, size: 21),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    onPressed: () => LocalVideosScreen.open(context),
                  ),
                // choose which rows Home shows (and Live TV categories)
                IconButton(
                  tooltip: t('Customize Home', 'হোম সাজান'),
                  icon: const Icon(Icons.tune_rounded, size: 21),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CustomizePage())),
                ),
                // My List: Watch later + Favourites
                IconButton(
                  tooltip: t('My List', 'আমার তালিকা'),
                  icon: const Icon(Icons.bookmarks_outlined, size: 21),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyListPage())),
                ),
                const SizedBox(width: 6),
              ],
            ),
            const SliverToBoxAdapter(child: StatusStrip()),
            const SliverToBoxAdapter(child: SupporterNudgeCard()),
            // "New: your own videos" once, then the viewer's own videos as a row
            const SliverToBoxAdapter(child: MyVideosHome()),
            if (cat.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: EmptyHint()))
            else ...[
              if (hero != null) SliverToBoxAdapter(child: _Hero(hero)),
              if (ViewPrefs.showsHome('live-matches')) const SliverToBoxAdapter(child: _HomeLiveMatches()),
              if (shelves.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
                    child: Column(children: [
                      Text(t('All Home rows are switched off.', 'হোম-এর সব সারি বন্ধ করা আছে।'), style: const TextStyle(color: Colors.white60)),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CustomizePage())),
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: Text(t('Customize Home', 'হোম সাজান')),
                      ),
                    ]),
                  ),
                ),
              SliverList.builder(
                itemCount: shelves.length,
                itemBuilder: (_, i) {
                  final s = shelves[i];
                  final cat0 = _catOf(s.id);
                  return ShelfView(
                    shelf: s,
                    onAll: cat0 == null ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SeeAll(title: t(s.title, s.titleBn), category: cat0.$1, type: cat0.$2))),
                    onRemove: s.id == 'continue' ? (title) => ref.read(playbackControllerProvider.notifier).forgetContinue(title.key) : null,
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          ]),
        );
      },
    );
  }

  /// newest title that has a picture (changes as new things arrive)
  static Title? _pickHero(List<Title> cat) {
    final l = cat.where((x) => x.meta?.backdrop != null && !x.tags.contains('CAM')).toList()..sort((a, b) => freshness(b).compareTo(freshness(a)));
    if (l.isNotEmpty) return l.first;
    final p = cat.where((x) => x.poster != null).toList()..sort((a, b) => freshness(b).compareTo(freshness(a)));
    return p.isEmpty ? null : p.first;
  }

  /// row id → (category, type) for "See all"
  static (String, String?)? _catOf(String id) => switch (id) {
        'new-movies' => ('all', 'movie'),
        'new-series' => ('all', 'series'),
        'bangla' => ('Bangla', null),
        'hindi' => ('Hindi', null),
        'english' => ('English', null),
        'south' => ('South Indian', null),
        'imdb' => ('IMDb Top', null),
        'dual' => ('Dual Audio', null),
        'korean' => ('Korean', null),
        'animation' => ('Animation', null),
        'anime' => ('Anime', null),
        'documentary' => ('Documentary', null),
        'foreign' => ('Foreign', null),
        _ => null,
      };
}

class _Hero extends StatelessWidget {
  const _Hero(this.title);
  final Title title;

  @override
  Widget build(BuildContext context) {
    Engine.wantMeta(title);
    final m = title.meta;
    final img = m?.backdrop ?? title.image;
    final w = MediaQuery.of(context).size.width;
    return MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(
      onTap: () => openTitle(context, title),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        // PC windows are wide: keep the banner to about half the window height
        height: (w * 0.62).clamp(180.0, MediaQuery.of(context).size.height * 0.5 < 180 ? 180.0 : MediaQuery.of(context).size.height * 0.5).toDouble(),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: ink800),
        child: Stack(fit: StackFit.expand, children: [
          if (img != null)
            CachedNetworkImage(
              imageUrl: img,
              fit: BoxFit.cover,
              memCacheWidth: AppState.tv ? 800 : 1080,
              fadeInDuration: AppState.tv ? Duration.zero : const Duration(milliseconds: 160),
              errorWidget: (_, __, ___) => Poster(title: title),
            )
          else
            Poster(title: title),
          const DecoratedBox(
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87], stops: [0.35, 1])),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.1)),
              const SizedBox(height: 6),
              Row(children: [
                if (title.year != null) Text('${title.year}   ', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                if (m?.rating != null) ...[
                  const Icon(Icons.star_rounded, size: 16, color: amber),
                  Text(' ${m!.rating}   ', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ],
                if (m?.genres.isNotEmpty ?? false) Flexible(child: Text(m!.genres.take(2).join(' · '), overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                FilledButton.icon(
                  autofocus: AppState.tv, // the remote starts on Play
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, visualDensity: VisualDensity.compact).copyWith(
                    side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? BorderSide(color: AppTheme.accent, width: 3.5) : null),
                    shadowColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? AppTheme.accent.withValues(alpha: 0.85) : Colors.transparent),
                    elevation: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? 10 : 0),
                  ),
                  onPressed: () => openTitle(context, title),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(t('Play', 'দেখুন'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, visualDensity: VisualDensity.compact).copyWith(
                    side: WidgetStateProperty.resolveWith((s) => BorderSide(color: s.contains(WidgetState.focused) ? Colors.white : Colors.white38, width: s.contains(WidgetState.focused) ? 3 : 1)),
                    backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Colors.white.withValues(alpha: 0.24) : Colors.transparent),
                  ),
                  onPressed: () => MyLists.toggle('later', title.key),
                  icon: Icon(MyLists.has('later', title.key) ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined, size: 20),
                  label: Text(t('Watch later', 'পরে দেখব')),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    ));
  }
}


/// Breathing red LIVE beacon dot (smoothly rises & dims in brightness + glow)
class _LiveGlowDot extends StatefulWidget {
  const _LiveGlowDot({this.size = 9, this.color = brand});
  final double size;
  final Color color;
  @override
  State<_LiveGlowDot> createState() => _LiveGlowDotState();
}

class _LiveGlowDotState extends State<_LiveGlowDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final v = Curves.easeInOut.transform(_c.value);
          return Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withValues(alpha: 0.45 + 0.55 * v),
              boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.3 + 0.65 * v), blurRadius: 4 + 10 * v, spreadRadius: 1.5 * v)],
            ),
          );
        },
      );
}

/// Shown on Home ONLY when a Football/Cricket match is LIVE AND a working reachable sports channel exists on this ISP.
class _HomeLiveMatches extends StatefulWidget {
  const _HomeLiveMatches();
  @override
  State<_HomeLiveMatches> createState() => _HomeLiveMatchesState();
}

class _HomeLiveMatchesState extends State<_HomeLiveMatches> {
  List<FbMatch> live = const [];
  final Map<String, Channel?> _activeChans = {};
  Timer? _t;

  @override
  void initState() {
    super.initState();
    Engine.channels.addListener(_onChannelsReady);
    _load();
    _t = Timer.periodic(const Duration(minutes: 2), (_) => _load());
  }

  @override
  void dispose() {
    Engine.channels.removeListener(_onChannelsReady);
    _t?.cancel();
    super.dispose();
  }

  void _onChannelsReady() {
    if (Engine.channels.value.isNotEmpty) unawaited(_probeLive());
  }

  Future<void> _load() async {
    final res = await Future.wait([fetchFootballMatches(), fetchCricketMatches()]);
    if (!mounted) return;
    final allLive = [...res[0], ...res[1]].where((m) => m.state == 'in').take(10).toList();
    setState(() => live = allLive);
    unawaited(_probeLive());
  }

  Future<void> _probeLive() async {
    final chans = Engine.channels.value;
    if (chans.isEmpty || live.isEmpty) return;
    final assigned = await IspChannelProber.resolveExclusiveActiveChannels(live.take(10).toList(), chans);
    if (!mounted) return;
    setState(() => _activeChans.addAll(assigned));
  }

  Future<void> _openMatch(FbMatch m, List<Channel> chans) async {
    Channel? ch;
    if (_activeChans.containsKey(m.id)) {
      ch = _activeChans[m.id];
    } else {
      final assigned = await IspChannelProber.resolveExclusiveActiveChannels(live.take(10).toList(), chans);
      if (!mounted) return;
      setState(() => _activeChans.addAll(assigned));
      ch = _activeChans[m.id];
    }
    if (ch == null) {
      await showScoreOnlyMatchDialog(
        context,
        m,
        onBrowseLiveTv: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => FootballPage(initial: live.where((x) => x.code != 'cricket').toList(), initialCricket: live.where((x) => x.code == 'cricket').toList(), initialSport: m.code == 'cricket' ? 'cricket' : 'football')),
        ),
      );
      return;
    }
    toast(context, t('${m.home} vs ${m.away} — opening ${ch.name}', '${m.home} vs ${m.away} — ${ch.name} চালু হচ্ছে'));
    final url = await Engine.channelUrl(ch);
    if (!mounted) return;
    await playFile(context, PlayItem(title: ch.name, file: MediaFile(url: url, name: ch.name, format: 'hls'), titleKey: 'live:${ch.id}', live: true));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Engine.channels, AppState.lang]),
      builder: (context, _) {
        final chans = Engine.channels.value;
        if (live.isEmpty || chans.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
              child: Row(children: [
                const _LiveGlowDot(size: 9.5),
                const SizedBox(width: 8),
                Text(t('Live Matches Now', 'এখন লাইভ খেলা'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FootballPage())),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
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
                itemCount: live.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final m = live[i];
                  final probed = _activeChans.containsKey(m.id);
                  final activeCh = _activeChans[m.id];
                  return SizedBox(
                    width: 215,
                    child: Material(
                      color: AppTheme.surface800,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: Pressable(
                        radius: 14,
                        ringInside: true,
                        onTap: () => _openMatch(m, chans),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Row(children: [
                              Expanded(child: Text('${m.code == 'cricket' ? '🏏' : '⚽'} ${m.league}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white60, fontWeight: FontWeight.w700))),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(5)),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const _LiveGlowDot(size: 5.5, color: Colors.white),
                                  const SizedBox(width: 4),
                                  Text(liveClockLabel(m.clock), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                                ]),
                              ),
                            ]),
                            _LiveTeamRow(name: m.home, logo: m.homeLogo, score: m.homeScore),
                            _LiveTeamRow(name: m.away, logo: m.awayLogo, score: m.awayScore),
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
        );
      },
    );
  }
} 

class _LiveTeamRow extends StatelessWidget {
  const _LiveTeamRow({required this.name, required this.logo, required this.score});
  final String name, logo, score;
  @override
  Widget build(BuildContext context) => Row(children: [
        teamLogoBadge(logo, name, size: 16),
        const SizedBox(width: 6),
        Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
        const SizedBox(width: 6),
        Flexible(child: Text(score, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900))),
      ]);
}
