/// One movie or series: backdrop, story, every copy on every working server, seasons & episodes.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';

import '../../../../core/catalog.dart';
import '../../../../core/types.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/new_episodes.dart';
import '../../../../ui/app.dart';
import '../../../playback/data/external_players.dart';
import '../../../playback/presentation/screens/player_screen.dart';
import '../../../downloads/presentation/widgets/download_button.dart';
import '../../../../ui/widgets.dart';
import '../../../../ui/focus_style.dart';

class TitlePage extends StatefulWidget {
  const TitlePage({super.key, required this.titleKey, this.initial});
  final String titleKey;
  final Title? initial;
  @override
  State<TitlePage> createState() => _TitlePageState();
}

class _TitlePageState extends State<TitlePage> {
  late Title? show = Engine.byKey(widget.titleKey) ?? widget.initial;
  List<(ServerEntry, Resolved)>? copies;
  int season = 1;
  final _playFocus = FocusNode(debugLabel: 'title-play');
  bool _pendingAutoPlay = false;

  @override
  void initState() {
    super.initState();
    _load();
    // Always land directly on the Play button (not top-left Back arrow!) so 1 press of OK plays immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusPlay());
  }

  @override
  void dispose() {
    _playFocus.dispose();
    super.dispose();
  }

  void _focusPlay({bool force = false}) {
    if (!mounted || !_playFocus.canRequestFocus || _playFocus.context == null) return;
    final cur = FocusManager.instance.primaryFocus;
    if (force || cur == null || cur == _playFocus || cur.debugLabel == null) {
      _playFocus.requestFocus();
    }
  }

  void _triggerPrimaryPlay() {
    final s = show;
    if (s == null) return;
    if (copies == null) {
      if (!_pendingAutoPlay) setState(() => _pendingAutoPlay = true);
      return;
    }
    final eps = _episodes();
    final files = _files();
    if (eps.isNotEmpty) {
      final e = goOnWith(s.key, eps) ?? eps.first;
      _play(e.files.first, label: '${s.name} · S${e.season} E${e.episode}', ep: e, eps: eps);
    } else if (files.isNotEmpty) {
      _play(files.first.$2);
    }
  }

  Future<void> _load() async {
    final s = show;
    if (s == null) return;
    Engine.wantMeta(s);
    final r = await Engine.resolve(s);
    NewEpisodes.seen(s.key, r);
    if (!mounted) return;
    final shouldAutoPlay = _pendingAutoPlay;
    setState(() {
      copies = r;
      _pendingAutoPlay = false;
      final eps = _episodes();
      if (eps.isNotEmpty) {
        season = (goOnWith(s.key, eps) ?? eps.first).season;
      }
    });
    if (shouldAutoPlay) {
      _triggerPrimaryPlay();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusPlay());
    }
  }

  static final _camRe = RegExp(r'\b(hd-?cam|cam-?rip|camrip|hdts|hdtc|telesync|predvd|dvdscr)\b', caseSensitive: false);
  static final _qualRe = RegExp(r'\b(2160p|4k|uhd|1080p|720p|576p|480p|360p)\b', caseSensitive: false);
  static const _qualScoreBest = {'2160p': 60, '4k': 60, 'uhd': 60, '1080p': 50, '720p': 40, '576p': 30, '480p': 20, '360p': 10};
  static const _qualScoreTv1080 = {'1080p': 65, '720p': 50, '2160p': 45, '4k': 45, 'uhd': 45, '576p': 30, '480p': 20, '360p': 10};
  static const _qualScoreTv720 = {'720p': 65, '1080p': 50, '576p': 35, '480p': 25, '2160p': 20, '4k': 20, 'uhd': 20, '360p': 15};

  /// Android TV & 2 GB RAM projectors default to 1080p (butter-smooth on 1080p native panels & 2 GB RAM)
  /// unless user picks 4K/720p in Settings; higher-RAM phones/PC/iOS pick 4K → 1080p → 720p → SD → CAM.
  static int _fileRank(MediaFile f) {
    final text = '${f.name} ${f.url}';
    if (_camRe.hasMatch(text)) return -100;
    final q = (f.quality ?? _qualRe.firstMatch(text)?.group(1))?.toLowerCase();
    final table = Engine.constrained
        ? switch (AppState.tvQuality.value) {
            '4k' => _qualScoreBest,
            '720p' => _qualScoreTv720,
            _ => _qualScoreTv1080,
          }
        : _qualScoreBest;
    return q != null ? (table[q] ?? 25) : 25;
  }

  /// every episode, one entry per season+episode (several servers → several files, best quality first)
  List<Episode> _episodes() {
    final by = <String, Episode>{};
    final lats = <String, int>{};
    final favs = <String>{};
    for (final (sv, r) in copies ?? const <(ServerEntry, Resolved)>[]) {
      final lat = sv.latencyMs ?? 999999;
      final fav = AppState.isFavServer(sv.id);
      for (final e in r.episodes ?? const <Episode>[]) {
        for (final f in e.files) {
          lats.putIfAbsent(f.url, () => lat);
          if (fav) favs.add(f.url);
        }
        final k = '${e.season}:${e.episode}';
        final have = by[k];
        by[k] = have == null ? Episode(season: e.season, episode: e.episode, title: e.title, files: [...e.files]) : (have..files.addAll(e.files));
      }
    }
    for (final e in by.values) {
      e.files.sort((a, b) {
        // favourite servers first (#16), then quality, then the fastest
        final fv = (favs.contains(b.url) ? 1 : 0) - (favs.contains(a.url) ? 1 : 0);
        if (fv != 0) return fv;
        final r = _fileRank(b).compareTo(_fileRank(a));
        return r != 0 ? r : (lats[a.url] ?? 999999).compareTo(lats[b.url] ?? 999999);
      });
    }
    final l = by.values.toList()..sort((a, b) => a.season != b.season ? a.season - b.season : a.episode - b.episode);
    return l;
  }

  List<(ServerEntry, MediaFile)> _files() {
    final l = <(ServerEntry, MediaFile)>[
      for (final (sv, r) in copies ?? const <(ServerEntry, Resolved)>[])
        for (final f in r.files) (sv, f),
    ];
    l.sort((a, b) {
      final fv = (AppState.isFavServer(b.$1.id) ? 1 : 0) - (AppState.isFavServer(a.$1.id) ? 1 : 0);
      if (fv != 0) return fv;
      final r = _fileRank(b.$2).compareTo(_fileRank(a.$2));
      return r != 0 ? r : (a.$1.latencyMs ?? 999999).compareTo(b.$1.latencyMs ?? 999999);
    });
    return l;
  }

  Future<void> _play(MediaFile f, {String? label, Episode? ep, List<Episode>? eps}) async {
    final s = show!;
    if (ep != null) Progress.setLastEpisode(s.key, ep.season, ep.episode);
    PlayItem? nextOf(Episode e) {
      final l = eps ?? const <Episode>[];
      final i = l.indexWhere((x) => x.season == e.season && x.episode == e.episode);
      if (i < 0 || i + 1 >= l.length) return null;
      final n = l[i + 1];
      return PlayItem(
        title: '${s.name} · S${n.season} E${n.episode}',
        file: n.files.first,
        alternatives: n.files.skip(1).toList(),
        titleKey: s.key,
        season: n.season,
        episode: n.episode,
        onStart: () => Progress.setLastEpisode(s.key, n.season, n.episode),
        next: () => nextOf(n),
      );
    }

    await playFile(
      context,
      PlayItem(
        title: label ?? s.name,
        file: f,
        // every other copy (other qualities / servers) for the player's Quality menu
        alternatives: [...(ep?.files ?? _files().map((x) => x.$2)).where((x) => x.url != f.url)],
        titleKey: s.key,
        season: ep?.season,
        episode: ep?.episode,
        next: ep == null ? null : () => nextOf(ep),
      ),
    );
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusPlay(force: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Engine.changed, AppState.lang, AppTheme.current]),
      builder: (context, _) {
        final s = show;
        final bgCol = AppTheme.surfaceBg;
        if (s == null) return Scaffold(backgroundColor: bgCol, appBar: AppBar(backgroundColor: bgCol), body: Center(child: Text(t('Not found', 'পাওয়া যায়নি'))));
        final m = s.meta;
        final w = MediaQuery.of(context).size.width;
        final h = MediaQuery.of(context).size.height;
        // wide windows (PC): the picture would fill the whole window and push the name and Play out of view
        final picH = (w * 0.62).clamp(0.0, h * 0.45 < 220 ? 220.0 : h * 0.45).toDouble();
        final eps = _episodes();
        final files = _files();
        final seasons = eps.map((e) => e.season).toSet().toList()..sort();
        return Scaffold(
          backgroundColor: bgCol,
          body: CustomScrollView(slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: picH,
              backgroundColor: bgCol,
              surfaceTintColor: Colors.transparent,
              flexibleSpace: FlexibleSpaceBar(
                background: Stack(fit: StackFit.expand, children: [
                  if (m?.backdrop != null) CachedNetworkImage(imageUrl: m!.backdrop!, fit: BoxFit.cover) else Poster(title: s),
                  DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black26, bgCol], stops: const [0.4, 1]))),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    SizedBox(width: 92, child: AspectRatio(aspectRatio: 2 / 3, child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Poster(title: s)))),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.1)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          if (s.year != null) Text(bnNum(s.year!), style: const TextStyle(color: Colors.white70)),
                          if (m?.rating != null)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.star_rounded, size: 17, color: amber),
                              Text(' ${m!.rating}', style: const TextStyle(color: amber, fontWeight: FontWeight.w700)),
                            ]),
                          if (m?.runtime != null) Text(m!.runtime!, style: const TextStyle(color: Colors.white70)),
                          if (qualityLabel(s) != null) Tag(qualityLabel(s)!),
                          Text(s.type == 'series' ? t('Series', 'সিরিজ') : t('Movie', 'মুভি'), style: const TextStyle(color: Colors.white54)),
                        ]),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  _PlayButton(
                    focusNode: _playFocus,
                    loading: copies == null,
                    starting: _pendingAutoPlay,
                    none: copies != null && files.isEmpty && eps.isEmpty,
                    label: _resumeLabel(s, eps),
                    onPressed: _triggerPrimaryPlay,
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    _ListButton(list: 'later', titleKey: s.key, on: Icons.bookmark_added_rounded, off: Icons.bookmark_add_outlined, label: t('Watch later', 'পরে দেখব')),
                    const SizedBox(width: 10),
                    _ListButton(list: 'fav', titleKey: s.key, on: Icons.favorite_rounded, off: Icons.favorite_border_rounded, label: t('Favourite', 'পছন্দের')),
                    if (!AppState.tv && !kIsWeb && (files.isNotEmpty || eps.isNotEmpty)) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OfflineDownloadButton(
                          titleKey: s.key,
                          title: s.name,
                          poster: s.poster,
                          file: eps.isNotEmpty ? eps.first.files.first : files.first.$2,
                          subtitle: eps.isNotEmpty ? 'S${eps.first.season} E${eps.first.episode}' : (files.first.$2.quality ?? ''),
                          season: eps.isNotEmpty ? eps.first.season : null,
                          episode: eps.isNotEmpty ? eps.first.episode : null,
                        ),
                      ),
                    ],
                  ]),
                  if (m?.trailer != null && m!.trailer!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        style: JFocus.secondary(),
                        onPressed: () => openUrl('https://www.youtube.com/watch?v=${Uri.encodeComponent(m.trailer!)}'),
                        icon: const Icon(Icons.ondemand_video_rounded, size: 19),
                        label: Text(t('Watch Trailer', 'ট্রেইলার দেখুন'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                  // PC: open the film in VLC / PotPlayer / … (the chosen player, else the first one found)
                  if (ExternalPlayers.supported && files.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _OpenInPlayerButton(
                      item: () => PlayItem(
                        title: s.name,
                        file: files.first.$2,
                        alternatives: _files().map((x) => x.$2).where((x) => x.url != files.first.$2.url).toList(),
                        titleKey: s.key,
                      ),
                    ),
                  ],
                  if (m?.overview != null) ...[
                    const SizedBox(height: 16),
                    Text(m!.overview!, style: const TextStyle(color: Colors.white70, height: 1.5)),
                  ],
                  if (m?.genres.isNotEmpty ?? false) ...[
                    const SizedBox(height: 10),
                    Text(m!.genres.join(' · '), style: const TextStyle(color: Colors.white54, fontSize: 13)),
                  ],
                  if (m?.director.isNotEmpty ?? false) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${t('Director', 'পরিচালক')}:', style: const TextStyle(color: Colors.white54, fontSize: 13)),
                        for (final name in m!.director)
                          Pressable(
                            onTap: () => AppState.openSearch(context, name),
                            radius: 16,
                            ringInside: true,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
                              child: Text(name, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (m?.cast.isNotEmpty ?? false) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${t('Cast', 'অভিনয়ে')}:', style: const TextStyle(color: Colors.white54, fontSize: 13)),
                        for (final name in m!.cast)
                          Pressable(
                            onTap: () => AppState.openSearch(context, name),
                            radius: 16,
                            ringInside: true,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
                              child: Text(name, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ]),
              ))),
            ),
            if (copies == null)
              const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(32), child: Center(child: LoaderRing(size: 56))))
            else if (eps.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 56,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 14, 16, 4), children: [
                    for (final se in seasons)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(t('Season $se', 'সিজন ${bnNum(se)}') + _seasonBadge(s.key, eps, se)),
                          selected: se == season,
                          onSelected: (_) => setState(() => season = se),
                          selectedColor: AppTheme.accent,
                          labelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                          backgroundColor: AppTheme.surface700,
                          side: BorderSide.none,
                          showCheckmark: false,
                        ),
                      ),
                  ]),
                ),
              ),
              SliverToBoxAdapter(child: _SeasonProgress(titleKey: s.key, eps: eps, season: season)),
              SliverList.builder(
                itemCount: eps.where((e) => e.season == season).length,
                itemBuilder: (_, i) {
                  final e = eps.where((x) => x.season == season).elementAt(i);
                  final pkey = Progress.keyFor(s.key, season: e.season, episode: e.episode);
                  final done = Progress.pos(pkey, legacyUrl: e.files.first.url);
                  final seen = Progress.watched(pkey);
                  final part = Progress.partOf(pkey, legacyUrl: e.files.first.url);
                  final left = Progress.leftOf(pkey, legacyUrl: e.files.first.url);
                  final next = !seen && _upNext(s.key, eps, season) == e.episode;
                  final name = e.title.isNotEmpty && !RegExp(r'^\d+$').hasMatch(e.title) ? e.title : '';
                  final status = seen
                      ? t('Watched', 'দেখা হয়েছে')
                      : left > 0
                          ? t('${(part * 100).round()}% · ${(left / 60).ceil()} min left', '${bnNum((part * 100).round())}% · ${bnNum((left / 60).ceil())} মিনিট বাকি')
                          : done > 0
                              ? t('stopped at ${fmtTime(done)}', '${fmtTime(done)}-এ থেমেছিলেন')
                              : next
                                  ? t('Up next', 'পরের পর্ব')
                                  : '';
                  return _FocusableTile(
                    onTap: () => _play(e.files.first, label: '${s.name} · S${e.season} E${e.episode}', ep: e, eps: eps),
                    // press and hold (TV: hold OK): mark watched / not watched by hand (#127)
                    onLongPress: () {
                      final lb = '${s.name} · S${e.season} E${e.episode}';
                      if (seen) {
                        Progress.markUnwatched(s.key, pkey, legacyUrl: e.files.first.url, label: lb);
                      } else {
                        // a series that isn't in "Continue watching" isn't put there by hand
                        Progress.markWatched(s.key, pkey, legacyUrl: e.files.first.url, label: lb, more: Progress.continueKeys().contains(s.key) && e != eps.last);
                      }
                      setState(() {});
                      ScaffoldMessenger.maybeOf(context)
                        ?..clearSnackBars()
                        ..showSnackBar(SnackBar(
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(milliseconds: 1400),
                          content: Text(seen ? t('Marked as not watched', 'দেখা হয়নি করে দেওয়া হলো') : t('Marked as watched ✓', 'দেখা হয়েছে চিহ্ন দেওয়া হলো ✓')),
                        ));
                    },
                    progress: part,
                    leading: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: seen ? AppTheme.accent : AppTheme.surface700,
                        border: Border.all(color: seen ? Colors.transparent : part > 0 ? AppTheme.accent : next ? Colors.white70 : Colors.transparent, width: 2.2),
                      ),
                      child: seen
                          ? const Icon(Icons.check_rounded, color: Colors.white, size: 22)
                          : Text(bnNum(e.episode), style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                    title: Text(t('Episode ${e.episode}', 'পর্ব ${bnNum(e.episode)}'), style: TextStyle(fontWeight: FontWeight.w700, color: seen ? Colors.white60 : Colors.white)),
                    subtitle: Text.rich(
                      TextSpan(children: [
                        if (name.isNotEmpty) TextSpan(text: status.isEmpty ? name : '$name · '),
                        if (status.isNotEmpty) TextSpan(text: status, style: TextStyle(color: seen ? AppTheme.accent : Colors.white60, fontWeight: seen ? FontWeight.w600 : FontWeight.w400)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white54),
                    ),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      OfflineDownloadButton(
                        compact: true,
                        titleKey: s.key,
                        title: s.name,
                        poster: s.poster,
                        file: e.files.first,
                        subtitle: 'S${e.season} E${e.episode}',
                        season: e.season,
                        episode: e.episode,
                      ),
                      const Icon(Icons.play_circle_fill_rounded, color: Colors.white70, size: 32),
                    ]),
                  );
                },
              ),
            ] else if (files.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 22, 16, 6),
                  child: Text(t('All copies (${files.length})', 'সব কপি (${bnNum(files.length)})'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
              SliverList.builder(
                itemCount: files.length,
                itemBuilder: (_, i) {
                  final (sv, f) = files[i];
                  final tags = fileTags(f.name);
                  return _FocusableTile(
                    onTap: () => _play(f),
                    leading: const Icon(Icons.movie_outlined, color: Colors.white54),
                    title: Text(
                      [if (f.quality != null) f.quality!, if (f.size != null) fmtSize(f.size), ...tags].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text('${AppState.isFavServer(sv.id) ? '★ ' : ''}${sv.name}', style: const TextStyle(color: Colors.white54)),
                    trailing: const Icon(Icons.play_arrow_rounded),
                  );
                },
              ),
            ],
            // favourite servers (#16), like Normal Janala's ☆ on the title page: their files come first everywhere
            if ((copies ?? const []).isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 22, 16, 6),
                  child: Text(t('Favourite servers', 'প্রিয় সার্ভার'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
              SliverList.builder(
                itemCount: {for (final c in copies!) c.$1.id}.length,
                itemBuilder: (_, i) {
                  final seen = <String>{};
                  final svs = [for (final c in copies!) if (seen.add(c.$1.id)) c.$1];
                  final sv = svs[i];
                  final on = AppState.isFavServer(sv.id);
                  return _FocusableTile(
                    onTap: () {
                      AppState.toggleFavServer(sv.id);
                      setState(() {});
                    },
                    leading: Icon(on ? Icons.star_rounded : Icons.star_border_rounded, color: on ? const Color(0xFFFBBF24) : Colors.white54),
                    title: Text(sv.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(on ? t('Favourite server (its files first)', 'প্রিয় সার্ভার (এর ফাইল আগে)') : t('Make this server a favourite', 'এই সার্ভার প্রিয় করুন'),
                        style: TextStyle(color: on ? const Color(0xFFFBBF24) : Colors.white54)),
                  );
                },
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ]),
        );
      },
    );
  }

  /// " · 3/8" or " ✓" after the season name, once something of it was watched
  String _seasonBadge(String titleKey, List<Episode> eps, int se) {
    final st = _seasonStat(titleKey, eps, se);
    if (st.seen == 0) return '';
    return st.seen == st.total ? '  ✓' : '  ${bnNum(st.seen)}/${bnNum(st.total)}';
  }

  /// the episode to watch next in a season: the half-watched one, or the first unwatched after the last played
  int? _upNext(String titleKey, List<Episode> eps, int se) {
    return goOnWith(titleKey, [for (final e in eps) if (e.season == se) e])?.episode;
  }

  String _resumeLabel(Title s, List<Episode> eps) {
    if (eps.isNotEmpty) {
      final e = goOnWith(s.key, eps);
      if (e != null) return t('Continue S${e.season} E${e.episode}', 'চালিয়ে যান · সিজন ${bnNum(e.season)} পর্ব ${bnNum(e.episode)}');
      return t('Play S${eps.first.season} E${eps.first.episode}', 'দেখুন · সিজন ${bnNum(eps.first.season)} পর্ব ${bnNum(eps.first.episode)}');
    }
    return (Progress.fraction(s.key) ?? 0) > 0 ? t('Continue', 'যেখানে থেমেছিলেন সেখান থেকে') : t('Play', 'দেখুন');
  }
}

/// The episode to go on with: the one played last, or once that is watched the next unwatched one. null = nothing played
/// yet, or nothing left. [eps] in watching order.
Episode? goOnWith(String titleKey, List<Episode> eps) {
  final last = Progress.lastEpisode(titleKey);
  final at = eps.indexWhere((e) => '${e.season}:${e.episode}' == last);
  if (at < 0) return null;
  bool seen(Episode e) => Progress.watched(Progress.keyFor(titleKey, season: e.season, episode: e.episode));
  return seen(eps[at]) ? eps.skip(at + 1).where((e) => !seen(e)).firstOrNull : eps[at];
}

/// CAM / Dual Audio / Subtitles labels from a file name
List<String> fileTags(String name) => [
      if (RegExp(r'\b(cam-?rip|hdcam|hdts|camrip|predvd)\b', caseSensitive: false).hasMatch(name)) 'CAM',
      if (RegExp(r'dual[ .-]?audio', caseSensitive: false).hasMatch(name)) 'Dual Audio',
      if (RegExp(r'\b(esub|msub|subs?)\b', caseSensitive: false).hasMatch(name)) 'Sub',
    ];

/// Play / Continue: always Janala's accent colour (never flips to white). Remote / keyboard focus adds
/// a white ring, a slightly brighter fill, a soft glow and a small lift; mouse hover only brightens it.
/// Auto-focused on open, so on TV one OK press plays right away.
class _PlayButton extends StatefulWidget {
  const _PlayButton({
    required this.focusNode,
    required this.loading,
    required this.starting,
    required this.none,
    required this.label,
    required this.onPressed,
  });
  final FocusNode focusNode;
  final bool loading, starting, none;
  final String label;
  final VoidCallback onPressed;

  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent;
    final disabled = widget.none;
    final fg = disabled ? Colors.white38 : Colors.white;
    final text = widget.starting
        ? t('Starting playback…', 'ভিডিও চালু হচ্ছে…')
        : (widget.loading
            ? t('Finding copies…', 'কপি খোঁজা হচ্ছে…')
            : (widget.none ? t('Not reachable on this internet', 'এই ইন্টারনেটে চলছে না') : widget.label));

    return JFocusLift(
      controller: _states,
      glow: disabled ? null : accent,
      radius: 14,
      scale: 1.015,
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton.icon(
          focusNode: widget.focusNode,
          autofocus: true,
          statesController: _states,
          style: JFocus.primary(accent, disabled: disabled),
          onPressed: disabled ? null : widget.onPressed,
          icon: (widget.loading || widget.starting)
              ? SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2.5, color: fg))
              : Icon(Icons.play_arrow_rounded, size: 30, color: fg),
          label: Text(text, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: fg)),
        ),
      ),
    );
  }
}

/// Watch later / Favourite: clear glass buttons; remote focus = white ring + glass, hover = faint glass.
class _ListButton extends StatefulWidget {
  const _ListButton({required this.list, required this.titleKey, required this.on, required this.off, required this.label});
  final String list, titleKey, label;
  final IconData on, off;

  @override
  State<_ListButton> createState() => _ListButtonState();
}

class _ListButtonState extends State<_ListButton> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final has = MyLists.has(widget.list, widget.titleKey);
    return Expanded(
      child: JFocusLift(
        controller: _states,
        glow: Colors.white,
        child: SizedBox(
          height: 44,
          child: OutlinedButton.icon(
            statesController: _states,
            style: JFocus.secondary(active: has, accent: AppTheme.accent),
            onPressed: () => MyLists.toggle(widget.list, widget.titleKey),
            icon: Icon(has ? widget.on : widget.off, size: 18),
            label: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}

class _FocusableTile extends StatefulWidget {
  const _FocusableTile({required this.onTap, this.onLongPress, this.leading, required this.title, this.subtitle, this.trailing, this.progress = 0});
  final VoidCallback onTap;
  /// press and hold (touch / mouse) or hold the remote's OK for 0.6 s
  final VoidCallback? onLongPress;
  /// 0..1: a thin bar along the bottom (how much of this episode was watched)
  final double progress;
  final Widget? leading, subtitle, trailing;
  final Widget title;

  @override
  State<_FocusableTile> createState() => _FocusableTileState();
}

class _FocusableTileState extends State<_FocusableTile> {
  bool _focused = false;
  DateTime? _okDown;

  static final _ok = {LogicalKeyboardKey.select, LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter, LogicalKeyboardKey.gameButtonA};

  /// with a hold action, OK runs on release: held ≥ 0.6 s = the hold action (key repeats ignored)
  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (widget.onLongPress == null || !_ok.contains(e.logicalKey)) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      _okDown ??= DateTime.now();
    } else if (e is KeyUpEvent) {
      final d = _okDown;
      _okDown = null;
      if (d == null) return KeyEventResult.handled;
      if (DateTime.now().difference(d).inMilliseconds >= 600) {
        widget.onLongPress!();
      } else {
        widget.onTap();
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          color: _focused ? Colors.white.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _focused ? Colors.white : Colors.transparent, width: 2.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _key,
          child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          leading: widget.leading,
          title: widget.title,
          subtitle: widget.subtitle,
          trailing: widget.trailing,
          onFocusChange: (f) {
            if (mounted && _focused != f) setState(() => _focused = f);
          },
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
        ),
          ),
          if (widget.progress > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: widget.progress < 0.04 ? 0.04 : widget.progress,
                child: Container(height: 3, color: AppTheme.accent),
              ),
            ),
        ]),
      ),
    );
  }
}

/// shared by the season chips, the summary card and "up next"
List<int> _seasonEps(List<Episode> eps, int se) => ({for (final e in eps) if (e.season == se) e.episode}.toList()..sort());
({int seen, int total, List<int> eps}) _seasonStat(String titleKey, List<Episode> eps, int se) {
  final list = _seasonEps(eps, se);
  final seen = list.where((ep) => Progress.watched(Progress.keyFor(titleKey, season: se, episode: ep))).length;
  return (seen: seen, total: list.length, eps: list);
}

/// "3 / 8 episodes watched" + one little bar per episode (full = watched, part = how far you got)
class _SeasonProgress extends StatelessWidget {
  const _SeasonProgress({required this.titleKey, required this.eps, required this.season});
  final String titleKey;
  final List<Episode> eps;
  final int season;

  @override
  Widget build(BuildContext context) {
    final st = _seasonStat(titleKey, eps, season);
    if (st.total == 0) return const SizedBox.shrink();
    final pct = (st.seen * 100 / st.total).round();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
              st.seen == st.total ? t('Season watched ✓', 'এই সিজন পুরো দেখা হয়েছে ✓') : t('${st.seen} / ${st.total} episodes watched', '${bnNum(st.seen)} / ${bnNum(st.total)} পর্ব দেখা হয়েছে'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
          Text(t('$pct%', '${bnNum(pct)}%'), style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 0; i < st.eps.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Stack(children: [
                  Container(height: 6, color: Colors.white.withValues(alpha: 0.1)),
                  FractionallySizedBox(
                    widthFactor: Progress.partOf(Progress.keyFor(titleKey, season: season, episode: st.eps[i])),
                    child: Container(height: 6, color: AppTheme.accent),
                  ),
                ]),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// PC: "Open in VLC" (the player chosen in Settings, else the first one found on this computer), from the saved place.
class _OpenInPlayerButton extends StatefulWidget {
  const _OpenInPlayerButton({required this.item});
  final PlayItem Function() item;
  @override
  State<_OpenInPlayerButton> createState() => _OpenInPlayerButtonState();
}

class _OpenInPlayerButtonState extends State<_OpenInPlayerButton> {
  ExternalPlayer? p;
  bool looked = false;

  @override
  void initState() {
    super.initState();
    () async {
      final x = await ExternalPlayers.resolve() ?? (await ExternalPlayers.installed()).firstOrNull;
      if (mounted) setState(() {
        p = x;
        looked = true;
      });
    }();
  }

  @override
  Widget build(BuildContext context) {
    if (!looked) return const SizedBox.shrink();
    final name = p?.name;
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: OutlinedButton.icon(
        style: JFocus.secondary(),
        onPressed: () async {
          if (p == null) {
            toast(context, t('No other player found on this computer — install VLC or PotPlayer, or choose its program in Settings → Player',
                'এই কম্পিউটারে অন্য কোনো প্লেয়ার পাওয়া যায়নি — VLC বা PotPlayer ইনস্টল করুন, বা Settings → প্লেয়ার থেকে প্রোগ্রামটা বেছে দিন'));
            return;
          }
          await openInExternalPlayer(context, widget.item(), player: p);
        },
        icon: const Icon(Icons.open_in_new_rounded, size: 19),
        label: Text(name != null ? t('Open in $name', '$name-এ খুলুন') : t('Open in another player', 'অন্য প্লেয়ারে খুলুন'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      ),
    );
  }
}
