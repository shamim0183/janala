/// Movies / Series pages: category chips, year chips, a poster grid (newest first). Also "See all".
library;

import 'dart:async';

import 'package:flutter/material.dart' hide Title;

import '../../../../core/catalog.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/sync.dart';
import '../../../../ui/app.dart';
import '../../../../ui/widgets.dart';

class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key, required this.type});
  final String type; // movie | series
  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  String cat = 'all';
  int? year;
  bool older = false;

  List<Title>? _srcCatalog;
  List<Title> _all = const [];
  List<int> _years = const [];
  List<int> _shown = const [];
  bool _hasImdbTop = false;
  String? _cachedCat;
  int? _cachedYear;
  bool? _cachedOlder;
  List<Title> _items = const [];

  void _ensureMemo(List<Title> raw) {
    if (!identical(raw, _srcCatalog)) {
      _srcCatalog = raw;
      _all = raw.where((x) => x.type == widget.type).toList();
      final counts = <int, int>{};
      var imdb = false;
      for (final x in _all) {
        if (x.year != null) counts[x.year!] = (counts[x.year!] ?? 0) + 1;
        if (!imdb && x.categories.contains('IMDb Top')) imdb = true;
      }
      _years = counts.keys.toList()..sort((a, b) => b.compareTo(a));
      _shown = _years.take(20).toList();
      _hasImdbTop = imdb;
      _cachedCat = null;
    }
    if (_cachedCat != cat || _cachedYear != year || _cachedOlder != older) {
      _cachedCat = cat;
      _cachedYear = year;
      _cachedOlder = older;
      _items = byCategory(_all, cat, year: year, older: older);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Engine.catalog, AppState.lang]),
      builder: (context, _) {
        _ensureMemo(Engine.catalog.value);
        final all = _all;
        final years = _years;
        final shown = _shown;
        final items = _items;
        final heading = widget.type == 'series' ? t('TV & Web Series', 'টিভি ও ওয়েব সিরিজ') : t('Movies', 'মুভি');
        return Scaffold(
          backgroundColor: AppTheme.surfaceBg,
          body: SafeArea(
            bottom: false,
            child: all.isEmpty
                ? Column(children: [_Head(heading, 0), const StatusStrip(), const Expanded(child: Center(child: EmptyHint()))])
                : PosterGrid(
                    items: items,
                    header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _Head(heading, items.length),
                      const StatusStrip(),
                      _Chips(
                        // "IMDb Top 250" only when a server here has such a folder (DhakaFlix…)
                        options: [
                          for (final (id, en, bn) in browseCats)
                            if (id != 'IMDb Top' || cat == id || _hasImdbTop) (id, t(en, bn)),
                        ],
                        selected: cat,
                        onPick: (v) => setState(() => cat = v),
                      ),
                      _Chips(
                        options: [('any', t('Any year', 'যেকোনো সাল')), for (final y in shown) ('$y', bnNum(y)), if (years.length > 20) ('older', t('Older', 'পুরনো'))],
                        selected: older ? 'older' : (year == null ? 'any' : '$year'),
                        onPick: (v) => setState(() {
                          older = v == 'older';
                          year = v == 'any' ? null : (older ? shown.last : int.parse(v));
                        }),
                      ),
                      if (items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(child: Text(t('Nothing here yet', 'এখানে এখনো কিছু নেই'), style: const TextStyle(color: Colors.white54))),
                        ),
                    ]),
                  ),
          ),
        );
      },
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text, this.count);
  final String text;
  final int count;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          if (count > 0) Text(t('${bnNum(count)} titles · newest first', '${bnNum(count)}টি · নতুনগুলো আগে'), style: const TextStyle(color: Colors.white54, fontSize: 13)),
        ]),
      );
}

class _Chips extends StatelessWidget {
  const _Chips({required this.options, required this.selected, required this.onPick});
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (id, label) = options[i];
          final on = id == selected;
          return Pressable(
            onTap: () => onPick(id),
            radius: 20,
            ringInside: true,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: on ? Colors.white : AppTheme.surface700, borderRadius: BorderRadius.circular(20)),
              child: Text(label, style: TextStyle(color: on ? Colors.black : Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5)),
            ),
          );
        },
      ),
    );
  }
}

/// "See all" from a Home row
class SeeAll extends StatelessWidget {
  const SeeAll({super.key, required this.title, required this.category, this.type});
  final String title, category;
  final String? type;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      appBar: AppBar(backgroundColor: AppTheme.surfaceBg, surfaceTintColor: Colors.transparent, title: Text(title)),
      body: ListenableBuilder(
        listenable: Engine.catalog,
        builder: (_, __) => PosterGrid(items: byCategory(Engine.catalog.value, category, type: type)),
      ),
    );
  }
}

/// Search: type (or speak) in Bangla or English; a year alone works too ("2025").
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final ctrl = TextEditingController();
  String q = '';
  List<Title> _results = const [];
  Timer? _debounce;
  int _seq = 0;

  void _onCatalogChanged() {
    if (q.trim().isNotEmpty) _runSearch(q, immediate: true);
  }

  @override
  void initState() {
    super.initState();
    Engine.catalog.addListener(_onCatalogChanged);
  }

  void _runSearch(String query, {bool immediate = false}) {
    _debounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _seq++;
      if (_results.isNotEmpty) setState(() => _results = const []);
      return;
    }
    Future<void> go() async {
      final seq = ++_seq;
      final found = await Engine.findAsync(trimmed);
      if (mounted && seq == _seq) setState(() => _results = found);
    }
    if (immediate) {
      unawaited(go());
    } else {
      _debounce = Timer(Duration(milliseconds: Engine.tv ? 160 : 70), () => unawaited(go()));
    }
  }

  void _setQuery(String v, {bool immediate = false}) {
    setState(() => q = v);
    _runSearch(v, immediate: immediate);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    Engine.catalog.removeListener(_onCatalogChanged);
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              controller: ctrl,
              autofocus: false,
              textInputAction: TextInputAction.search,
              onChanged: (v) => _setQuery(v),
              style: const TextStyle(fontSize: 16),
              decoration: InputDecoration(
                hintText: t('Movie, series or year…', 'মুভি, সিরিজ বা সাল লিখুন…'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => _setQuery((ctrl..clear()).text, immediate: true)),
                filled: true,
                fillColor: AppTheme.surface800,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: q.trim().isEmpty
                ? _Suggest(onPick: (v) => _setQuery((ctrl..text = v).text, immediate: true))
                : _results.isEmpty
                    ? Center(child: Text(t('Nothing found', 'কিছু পাওয়া যায়নি'), style: const TextStyle(color: Colors.white54)))
                    : PosterGrid(items: _results),
          ),
        ]),
      ),
    );
  }
}

class _Suggest extends StatelessWidget {
  const _Suggest({required this.onPick});
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context) {
    final y = DateTime.now().year;
    final quick = ['$y', '${y - 1}', 'Bangla', 'Hindi', 'Korean', 'Anime', 'Marvel', 'Avengers'];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final w in quick) ActionChip(label: Text(w), onPressed: () => onPick(w), backgroundColor: ink700, side: BorderSide.none),
      ]),
    );
  }
}

/// My List: Watch later and Favourites kept on this phone (opened from the bookmark on Home).
class MyListPage extends StatefulWidget {
  const MyListPage({super.key, this.list = 'later'});
  final String list;
  @override
  State<MyListPage> createState() => _MyListPageState();
}

class _MyListPageState extends State<MyListPage> {
  late String list = widget.list;

  @override
  void initState() {
    super.initState();
    if (SyncEngine.paired.value) unawaited(SyncEngine.pull());
  }

  static (String, String) _labelFromKey(String key) {
    final parts = key.split(':');
    final kind = parts.isNotEmpty && parts[0] == 'series' ? t('Series', 'সিরিজ') : t('Movie', 'মুভি');
    final raw = (parts.length > 1 ? parts[1] : key).replaceAll(RegExp(r'[-_]+'), ' ').trim();
    final title = raw.isNotEmpty ? '${raw[0].toUpperCase()}${raw.substring(1)}' : key;
    final year = parts.length > 2 ? parts[2] : '';
    return (title, year.isNotEmpty ? '$kind · $year' : kind);
  }

  @override
  Widget build(BuildContext context) {
    Widget chip(String id, IconData icon, String label) {
      final on = list == id;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          selected: on,
          onSelected: (_) => setState(() => list = id),
          showCheckmark: false,
          avatar: Icon(icon, size: 18, color: on ? Colors.white : Colors.white70),
          label: Text('$label (${MyLists.keys(id).length})'),
          labelStyle: TextStyle(color: on ? Colors.white : Colors.white70, fontWeight: FontWeight.w700),
          selectedColor: AppTheme.accent,
          backgroundColor: AppTheme.surface800,
          side: BorderSide(color: on ? AppTheme.accent : Colors.white12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      appBar: AppBar(backgroundColor: AppTheme.surfaceBg, surfaceTintColor: Colors.transparent, title: Text(t('My List', 'আমার তালিকা'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([Engine.catalog, Engine.changed]),
        builder: (_, __) {
          final keys = MyLists.keys(list);
          final items = <Title>[];
          final unmatched = <String>[];
          for (final k in keys) {
            final tt = Engine.byKey(k);
            if (tt != null) {
              items.add(tt);
            } else {
              unmatched.add(k);
            }
          }
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(children: [
                chip('later', Icons.bookmark_rounded, t('Watch later', 'পরে দেখব')),
                chip('fav', Icons.favorite_rounded, t('Favourites', 'পছন্দের')),
              ]),
            ),
            Expanded(
              child: items.isEmpty && unmatched.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          t('Nothing here yet. Open a movie or series and tap "Watch later" or "Favourite".', 'এখনো কিছু নেই। কোনো মুভি বা সিরিজ খুলে "পরে দেখব" বা "পছন্দের" চাপুন।'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white60, height: 1.5),
                        ),
                      ),
                    )
                  : unmatched.isEmpty
                      ? PosterGrid(items: items)
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                          children: [
                            if (items.isNotEmpty) ...[
                              SizedBox(
                                height: ((items.length / 3).ceil() * 210).toDouble().clamp(210, 620),
                                child: PosterGrid(items: items),
                              ),
                              const SizedBox(height: 16),
                            ],
                            Text(
                              t('SYNCED FROM YOUR OTHER DEVICE', 'অন্য ডিভাইস থেকে সিংক করা'),
                              style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 0.6),
                            ),
                            const SizedBox(height: 8),
                            for (final k in unmatched)
                              Builder(builder: (_) {
                                final (title, meta) = _labelFromKey(k);
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: AppTheme.surface800,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Row(children: [
                                    Icon(list == 'fav' ? Icons.favorite_rounded : Icons.bookmark_rounded, color: AppTheme.accent, size: 20),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$meta · ${t('Available on your home BDIX servers', 'আপনার হোম BDIX সার্ভারে পাওয়া যাবে')}',
                                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                                        ),
                                      ]),
                                    ),
                                    IconButton(
                                      tooltip: t('Remove', 'সরান'),
                                      icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white60),
                                      onPressed: () => MyLists.toggle(list, k),
                                    ),
                                  ]),
                                );
                              }),
                          ],
                        ),
            ),
          ]);
        },
      ),
    );
  }
}
