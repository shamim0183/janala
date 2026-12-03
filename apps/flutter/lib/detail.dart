import 'package:flutter/material.dart';

import 'core.dart';
import 'player.dart';
import 'widgets.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.meta});
  final Meta meta;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late Meta m = widget.meta;
  List<Source>? sources;
  bool metaLoaded = false, busy = false;
  int season = 1;

  @override
  void initState() {
    super.initState();
    Api.meta(m.type, m.id).then((x) {
      if (!mounted) return;
      setState(() {
        metaLoaded = true;
        if (x != null) {
          m = x;
          if (x.videos.isNotEmpty) season = x.videos.first.season;
        }
      });
    });
    if (m.type != 'series') {
      Api.streams(m.type, m.id).then((s) {
        if (mounted) setState(() => sources = s);
      });
    }
  }

  List<Episode> get eps => [...m.videos]..sort((a, b) => a.season != b.season ? a.season - b.season : a.episode - b.episode);

  Future<PlayItem?> Function()? _nextFor(List<Episode> all, int i) {
    if (i + 1 >= all.length) return null;
    return () async {
      final v = all[i + 1];
      final s = (await Api.streams('series', v.id)).where((x) => x.url != null).toList();
      if (s.isEmpty) return null;
      return PlayItem(title: '${m.name} · S${v.season} E${v.episode}', url: s.first.url!, subs: s.first.subs, key: v.id, meta: m.toJson(), next: _nextFor(all, i + 1));
    };
  }

  void _play(Source s, {String? key, String? title, Future<PlayItem?> Function()? next}) {
    if (s.url == null) {
      toast(context, t('This link only opens in a browser', 'এই লিংক শুধু ব্রাউজারে খোলে'));
      return;
    }
    Navigator.of(context)
        .push(fade(PlayerScreen(item: PlayItem(title: title ?? m.name, url: s.url!, subs: s.subs, key: key ?? m.id, meta: m.toJson(), next: next))))
        .then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _playEp(List<Episode> all, int i) async {
    if (busy) return;
    setState(() => busy = true);
    final v = all[i];
    final s = (await Api.streams('series', v.id)).where((x) => x.url != null).toList();
    if (!mounted) return;
    setState(() => busy = false);
    if (s.isEmpty) {
      toast(context, t('No working link for this episode on your ISP', 'এই পর্বের কোনো লিংক আপনার ISP-তে চলছে না'));
      return;
    }
    _play(s.first, key: v.id, title: '${m.name} · S${v.season} E${v.episode}', next: _nextFor(all, i));
  }

  Widget _note(String s) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(s, style: const TextStyle(color: Colors.white60, fontSize: 15)));

  String _epTitle(Episode v) =>
      v.title.isEmpty || RegExp(r'^episode\s*\d+$', caseSensitive: false).hasMatch(v.title) ? t('Episode ${v.episode}', 'পর্ব ${v.episode}') : '${v.episode}. ${v.title}';

  @override
  Widget build(BuildContext context) {
    final all = eps;
    final seasons = {for (final v in all) v.season}.toList()..sort();
    final resume = Progress.pos(m.id);
    final playable = sources?.where((s) => s.url != null).toList() ?? const <Source>[];
    final kids = <Widget>[
      Text(m.name, style: TextStyle(fontSize: App.tv ? 42 : 28, fontWeight: FontWeight.w800, height: 1.15)),
      const SizedBox(height: 10),
      Text([typeLabel(m.type), if (m.info != null) m.info!].join('  ·  '), style: const TextStyle(color: Colors.white70)),
      if (m.description != null) ...[
        const SizedBox(height: 14),
        Text(m.description!, maxLines: 6, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.5)),
      ],
      const SizedBox(height: 24),
    ];

    if (m.type != 'series') {
      if (sources == null) {
        kids.add(_note(t('Finding links on your ISP…', 'আপনার ISP-তে লিংক খোঁজা হচ্ছে…')));
      } else if (playable.isEmpty) {
        kids.add(_note(t('No working link on your ISP right now', 'এখন আপনার ISP-তে কোনো লিংক চলছে না')));
      } else {
        kids.add(Wrap(spacing: 12, runSpacing: 12, children: [
          Pill(
            icon: Icons.play_arrow_rounded,
            label: resume > 0 ? t('Resume', 'চালিয়ে যান') : t('Play', 'দেখুন'),
            primary: true,
            autofocus: true,
            onTap: () => _play(playable.first),
          ),
          if (resume > 0)
            Pill(
              icon: Icons.replay_rounded,
              label: t('Start over', 'শুরু থেকে'),
              onTap: () {
                App.prefs.remove('pos:${m.id}');
                _play(playable.first);
              },
            ),
        ]));
        if (playable.length > 1) {
          kids.add(const SizedBox(height: 28));
          kids.add(Text(t('Other sources', 'অন্য সোর্স'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)));
          kids.add(const SizedBox(height: 10));
          for (final s in playable) {
            final lines = s.title.split('\n');
            kids.add(TvTile(title: lines.first, subtitle: lines.skip(1).join(' '), leading: Icons.play_circle_outline_rounded, onTap: () => _play(s)));
          }
        }
      }
    } else if (all.isEmpty) {
      kids.add(_note(metaLoaded ? t('No episodes found on your ISP right now', 'এখন আপনার ISP-তে কোনো পর্ব পাওয়া যায়নি') : t('Loading episodes…', 'পর্ব লোড হচ্ছে…')));
    } else {
      if (seasons.length > 1) {
        kids.add(SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
            for (final s in seasons)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Pill(label: t('Season $s', 'সিজন $s'), primary: s == season, onTap: () => setState(() => season = s)),
              ),
          ]),
        ));
        kids.add(const SizedBox(height: 14));
      }
      var first = true;
      for (var i = 0; i < all.length; i++) {
        final v = all[i];
        if (v.season != season) continue;
        final p = Progress.pos(v.id);
        kids.add(TvTile(
          autofocus: first,
          leading: Icons.play_arrow_rounded,
          title: _epTitle(v),
          subtitle: p > 0 ? t('Resume from ${fmt(p)}', '${fmt(p)} থেকে চলবে') : null,
          onTap: () => _playEp(all, i),
        ));
        first = false;
      }
    }

    final w = MediaQuery.sizeOf(context).width;
    return Scaffold(
      body: Stack(fit: StackFit.expand, children: [
        if (m.background != null)
          Align(
            alignment: Alignment.topRight,
            child: FractionallySizedBox(
              widthFactor: App.tv ? 0.75 : 1,
              heightFactor: App.tv ? 1 : 0.45,
              child: Img(m.background, w: double.infinity, h: double.infinity, cacheW: 1280),
            ),
          ),
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [bg, Color(0xCC07070A), Color(0x3307070A)], stops: [0.3, 0.55, 1]))),
        const DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [bg, Color(0x0007070A)], stops: [0.2, 0.7])),
        ),
        SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(App.tv ? 64 : 18, App.tv ? 56 : 150, App.tv ? w * 0.38 : 18, 48),
            children: kids,
          ),
        ),
        if (busy) const Center(child: CircularProgressIndicator(color: accent)),
        if (!App.tv)
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.arrow_back_rounded)),
            ),
          ),
      ]),
    );
  }
}
