/// One movie or series: backdrop, story, every copy on every working server, seasons & episodes.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Title;

import '../../../../core/catalog.dart';
import '../../../../core/types.dart';
import '../../../../engine/engine.dart';
import '../../../../ui/app.dart';
import '../../../playback/presentation/screens/player_screen.dart';
import '../../../downloads/presentation/widgets/download_button.dart';
import '../../../../ui/widgets.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = show;
    if (s == null) return;
    Engine.wantMeta(s);
    final r = await Engine.resolve(s);
    if (!mounted) return;
    setState(() {
      copies = r;
      final eps = _episodes();
      if (eps.isNotEmpty) {
        final last = Progress.lastEpisode(s.key);
        season = last != null ? int.tryParse(last.split(':').first) ?? eps.first.season : eps.first.season;
        if (!eps.any((e) => e.season == season)) season = eps.first.season;
      }
    });
  }

  static final _camRe = RegExp(r'\b(hd-?cam|cam-?rip|camrip|hdts|hdtc|telesync|predvd|dvdscr)\b', caseSensitive: false);
  static final _qualRe = RegExp(r'\b(2160p|4k|uhd|1080p|720p|576p|480p|360p)\b', caseSensitive: false);
  static const _qualScoreBest = {'2160p': 60, '4k': 60, 'uhd': 60, '1080p': 50, '720p': 40, '576p': 30, '480p': 20, '360p': 10};
  static const _qualScoreTv1080 = {'1080p': 65, '720p': 50, '2160p': 45, '4k': 45, 'uhd': 45, '576p': 30, '480p': 20, '360p': 10};
  static const _qualScoreTv720 = {'720p': 65, '1080p': 50, '576p': 35, '480p': 25, '2160p': 20, '4k': 20, 'uhd': 20, '360p': 15};

  /// Android TV defaults to 1080p (smooth on 2 GB RAM TVs) unless user picks 4K/720p in Settings;
  /// Phone/PC/iOS pick 4K → 1080p → 720p → SD → Unknown → CAM.
  static int _fileRank(MediaFile f) {
    final text = '${f.name} ${f.url}';
    if (_camRe.hasMatch(text)) return -100;
    final q = (f.quality ?? _qualRe.firstMatch(text)?.group(1))?.toLowerCase();
    final table = Engine.tv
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
    for (final (sv, r) in copies ?? const <(ServerEntry, Resolved)>[]) {
      final lat = sv.latencyMs ?? 999999;
      for (final e in r.episodes ?? const <Episode>[]) {
        for (final f in e.files) {
          lats.putIfAbsent(f.url, () => lat);
        }
        final k = '${e.season}:${e.episode}';
        final have = by[k];
        by[k] = have == null ? Episode(season: e.season, episode: e.episode, title: e.title, files: [...e.files]) : (have..files.addAll(e.files));
      }
    }
    for (final e in by.values) {
      e.files.sort((a, b) {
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
      final r = _fileRank(b.$2).compareTo(_fileRank(a.$2));
      return r != 0 ? r : (a.$1.latencyMs ?? 999999).compareTo(b.$1.latencyMs ?? 999999);
    });
    return l;
  }

  void _play(MediaFile f, {String? label, Episode? ep, List<Episode>? eps}) {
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

    playFile(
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
                    loading: copies == null,
                    none: copies != null && files.isEmpty && eps.isEmpty,
                    label: _resumeLabel(s, eps),
                    onPressed: () {
                      if (eps.isNotEmpty) {
                        final last = Progress.lastEpisode(s.key);
                        final e = eps.firstWhere((x) => '${x.season}:${x.episode}' == last, orElse: () => eps.first);
                        _play(e.files.first, label: '${s.name} · S${e.season} E${e.episode}', ep: e, eps: eps);
                      } else if (files.isNotEmpty) {
                        _play(files.first.$2);
                      }
                    },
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
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => openUrl('https://www.youtube.com/watch?v=${Uri.encodeComponent(m.trailer!)}'),
                        icon: const Icon(Icons.ondemand_video_rounded, size: 19),
                        label: Text(t('Watch Trailer', 'ট্রেইলার দেখুন'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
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
                  if (m?.cast.isNotEmpty ?? false) ...[
                    const SizedBox(height: 6),
                    Text('${t('Cast', 'অভিনয়ে')}: ${m!.cast.join(', ')}', style: const TextStyle(color: Colors.white54, fontSize: 13)),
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
                          label: Text(t('Season $se', 'সিজন ${bnNum(se)}')),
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
              SliverList.builder(
                itemCount: eps.where((e) => e.season == season).length,
                itemBuilder: (_, i) {
                  final e = eps.where((x) => x.season == season).elementAt(i);
                  final pkey = Progress.keyFor(s.key, season: e.season, episode: e.episode);
                  final done = Progress.pos(pkey, legacyUrl: e.files.first.url);
                  final last = Progress.lastEpisode(s.key) == '${e.season}:${e.episode}';
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    leading: CircleAvatar(backgroundColor: last ? AppTheme.accent : AppTheme.surface700, child: Text(bnNum(e.episode), style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white))),
                    title: Text(t('Episode ${e.episode}', 'পর্ব ${bnNum(e.episode)}'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      [if (e.title.isNotEmpty && !RegExp(r'^\d+$').hasMatch(e.title)) e.title, if (done > 0) t('stopped at ${fmtTime(done)}', '${fmtTime(done)}-এ থেমেছিলেন')].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white54),
                    ),
                    trailing: const Icon(Icons.play_circle_fill_rounded, color: Colors.white70, size: 32),
                    onTap: () => _play(e.files.first, label: '${s.name} · S${e.season} E${e.episode}', ep: e, eps: eps),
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
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    leading: const Icon(Icons.movie_outlined, color: Colors.white54),
                    title: Text(
                      [if (f.quality != null) f.quality!, if (f.size != null) fmtSize(f.size), ...tags].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(sv.name, style: const TextStyle(color: Colors.white54)),
                    trailing: const Icon(Icons.play_arrow_rounded),
                    onTap: () => _play(f),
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

  String _resumeLabel(Title s, List<Episode> eps) {
    if (eps.isNotEmpty) {
      final last = Progress.lastEpisode(s.key);
      if (last != null) {
        final p = last.split(':');
        return t('Continue S${p[0]} E${p[1]}', 'চালিয়ে যান · সিজন ${bnNum(p[0])} পর্ব ${bnNum(p[1])}');
      }
      return t('Play S${eps.first.season} E${eps.first.episode}', 'দেখুন · সিজন ${bnNum(eps.first.season)} পর্ব ${bnNum(eps.first.episode)}');
    }
    return (Progress.fraction(s.key) ?? 0) > 0 ? t('Continue', 'যেখানে থেমেছিলেন সেখান থেকে') : t('Play', 'দেখুন');
  }
}

/// CAM / Dual Audio / Subtitles labels from a file name
List<String> fileTags(String name) => [
      if (RegExp(r'\b(cam-?rip|hdcam|hdts|camrip|predvd)\b', caseSensitive: false).hasMatch(name)) 'CAM',
      if (RegExp(r'dual[ .-]?audio', caseSensitive: false).hasMatch(name)) 'Dual Audio',
      if (RegExp(r'\b(esub|msub|subs?)\b', caseSensitive: false).hasMatch(name)) 'Sub',
    ];

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.loading, required this.none, required this.label, required this.onPressed});
  final bool loading, none;
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        onPressed: loading || none ? null : onPressed,
        icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white)) : const Icon(Icons.play_arrow_rounded, size: 28),
        label: Text(
          loading ? t('Finding copies…', 'কপি খোঁজা হচ্ছে…') : (none ? t('Not reachable on this internet', 'এই ইন্টারনেটে চলছে না') : label),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _ListButton extends StatelessWidget {
  const _ListButton({required this.list, required this.titleKey, required this.on, required this.off, required this.label});
  final String list, titleKey, label;
  final IconData on, off;
  @override
  Widget build(BuildContext context) {
    final has = MyLists.has(list, titleKey);
    final accent = AppTheme.accent;
    return Expanded(
      child: SizedBox(
        height: 44,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: has ? accent : Colors.white,
            side: BorderSide(color: has ? accent : Colors.white24),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () => MyLists.toggle(list, titleKey),
          icon: Icon(has ? on : off, size: 18),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}
