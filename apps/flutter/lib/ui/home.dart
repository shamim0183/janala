/// Home: a big featured title, then rows — Continue watching, Watch later, Favourites,
/// Trending, New movies, New series and every category.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;

import '../core/catalog.dart';
import '../engine/engine.dart';
import 'app.dart';
import 'browse.dart';
import 'widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Engine.catalog, Engine.changed, AppState.lang]),
      builder: (context, _) {
        final cat = Engine.catalog.value;
        final shelves = buildRows(cat, continueKeys: Progress.continueKeys(), lists: [
          ('later', 'Watch later', 'পরে দেখব', MyLists.keys('later')),
          ('fav', 'Favourites', 'পছন্দের', MyLists.keys('fav')),
        ]);
        final hero = _pickHero(cat);
        return RefreshIndicator(
          color: brand,
          onRefresh: () => Engine.start(force: true),
          child: CustomScrollView(slivers: [
            SliverAppBar(
              floating: true,
              backgroundColor: bg.withValues(alpha: 0.92),
              surfaceTintColor: Colors.transparent,
              titleSpacing: 16,
              // wide windows already show the logo in the side menu: no second one here
              title: MediaQuery.sizeOf(context).width >= 900 ? null : Row(children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/icon.png', width: 30, height: 30)),
                const SizedBox(width: 10),
                Text(t('Janala', 'জানালা'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22)),
              ]),
              actions: [
                // My List: Watch later + Favourites
                IconButton(
                  tooltip: t('My List', 'আমার তালিকা'),
                  icon: const Icon(Icons.bookmarks_outlined),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyListPage())),
                ),
                const SizedBox(width: 6),
              ],
            ),
            const SliverToBoxAdapter(child: StatusStrip()),
            if (cat.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: EmptyHint()))
            else ...[
              if (hero != null) SliverToBoxAdapter(child: _Hero(hero)),
              SliverList.builder(
                itemCount: shelves.length,
                itemBuilder: (_, i) {
                  final s = shelves[i];
                  final cat0 = _catOf(s.id);
                  return ShelfView(
                    shelf: s,
                    onAll: cat0 == null ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SeeAll(title: t(s.title, s.titleBn), category: cat0.$1, type: cat0.$2))),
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
    return GestureDetector(
      onTap: () => openTitle(context, title),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        // PC windows are wide: keep the banner to about half the window height
        height: (w * 0.62).clamp(180.0, MediaQuery.of(context).size.height * 0.5 < 180 ? 180.0 : MediaQuery.of(context).size.height * 0.5).toDouble(),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: ink800),
        child: Stack(fit: StackFit.expand, children: [
          if (img != null) CachedNetworkImage(imageUrl: img, fit: BoxFit.cover, errorWidget: (_, __, ___) => Poster(title: title)) else Poster(title: title),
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
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, visualDensity: VisualDensity.compact),
                  onPressed: () => openTitle(context, title),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(t('Play', 'দেখুন'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, visualDensity: VisualDensity.compact).copyWith(
                    side: WidgetStateProperty.resolveWith((s) => BorderSide(color: s.contains(WidgetState.focused) ? Colors.white : Colors.white38, width: s.contains(WidgetState.focused) ? 3 : 1)),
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
    );
  }
}
