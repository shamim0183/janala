/// Movies / Series pages: category chips, year chips, a poster grid (newest first). Also "See all".
library;

import 'dart:async';

import 'package:flutter/material.dart' hide Title;

import '../../../../core/catalog.dart';
import '../../../../core/people.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/problems.dart';
import '../../../../engine/people.dart';
import '../../../../engine/sync.dart';
import '../../../../ui/app.dart';
import '../../../../ui/tv_keyboard.dart';
import '../../../../ui/widgets.dart';
import '../../../live_tv/presentation/widgets/channel_search.dart' show listenForNames, voiceAvailable;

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
  String sort = 'new'; // new | rating | popular | year

  List<Title>? _srcCatalog;
  List<Title> _all = const [];
  List<int> _years = const [];
  List<int> _shown = const [];
  bool _hasImdbTop = false;
  String? _cachedCat;
  int? _cachedYear;
  bool? _cachedOlder;
  String? _cachedSort;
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
    if (_cachedCat != cat || _cachedYear != year || _cachedOlder != older || _cachedSort != sort) {
      _cachedCat = cat;
      _cachedYear = year;
      _cachedOlder = older;
      _cachedSort = sort;
      final base = byCategory(_all, cat, year: year, older: older);
      if (sort == 'new') {
        _items = base;
      } else {
        _items = List<Title>.of(base)
          ..sort((a, b) {
            if (sort == 'rating') {
              final r = (b.meta?.rating ?? -1).compareTo(a.meta?.rating ?? -1);
              return r != 0 ? r : freshness(b).compareTo(freshness(a));
            }
            if (sort == 'popular') {
              final h = b.hits.compareTo(a.hits);
              if (h != 0) return h;
              final s = b.sources.length.compareTo(a.sources.length);
              return s != 0 ? s : freshness(b).compareTo(freshness(a));
            }
            final y = (b.year ?? 0).compareTo(a.year ?? 0);
            return y != 0 ? y : freshness(b).compareTo(freshness(a));
          });
      }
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
                      _Head(heading, items.length, sort: sort),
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
                      _Chips(
                        options: [
                          ('new', t('Newest', 'নতুন আগে')),
                          ('rating', t('IMDb ★', 'IMDb রেটিং')),
                          ('popular', t('Popular', 'জনপ্রিয়')),
                          ('year', t('Release year', 'রিলিজ সাল')),
                        ],
                        selected: sort,
                        onPick: (v) => setState(() => sort = v),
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
  const _Head(this.text, this.count, {this.sort = 'new'});
  final String text;
  final int count;
  final String sort;
  @override
  Widget build(BuildContext context) {
    final sortLabel = switch (sort) {
      'rating' => t('by IMDb rating', 'IMDb রেটিং অনুযায়ী'),
      'popular' => t('most popular', 'জনপ্রিয়গুলো আগে'),
      'year' => t('by release year', 'রিলিজ সাল অনুযায়ী'),
      _ => t('newest first', 'নতুনগুলো আগে'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        if (count > 0) Text(t('${bnNum(count)} titles · $sortLabel', '${bnNum(count)}টি · $sortLabel'), style: const TextStyle(color: Colors.white54, fontSize: 13)),
      ]),
    );
  }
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
  static const _regions = [
    ('Bangla', 'Bangla', 'বাংলা'),
    ('Hindi', 'Hindi', 'হিন্দি'),
    ('English', 'English', 'ইংরেজি'),
    ('South Indian', 'South', 'সাউথ'),
    ('Korean', 'Korean', 'কোরিয়ান'),
    ('Anime', 'Anime', 'অ্যানিমে'),
    ('Animation', 'Animation', 'অ্যানিমেশন'),
    ('Dual Audio', 'Dual Audio', 'ডুয়াল অডিও'),
    ('Documentary', 'Documentary', 'ডকুমেন্টারি'),
    ('Foreign', 'World', 'বিদেশি'),
  ];
  static const _sorts = [
    ('relevance', 'Relevance', 'প্রাসঙ্গিক'),
    ('newest', 'Newest', 'নতুন'),
    ('rating', 'IMDb ★', 'IMDb ★'),
    ('popular', 'Popular', 'জনপ্রিয়'),
  ];

  final ctrl = TextEditingController();
  String q = '';
  List<Title> _found = const [];
  List<Title> _results = const []; // _found with the person's films merged in
  String _kind = 'all'; // all | person | movie | series
  String _region = 'all'; // all | category name (Korean, Bangla, Anime, ...)
  String _sort = 'relevance'; // relevance | newest | rating | popular
  /// films of an actor / director with this name (#148)
  PeopleHit _people = noPeople;
  Timer? _peopleT;
  /// a search for the text in the box is still running: never say "not found" meanwhile
  bool _pending = false;
  Timer? _debounce;
  String _peopleFor = '';
  int _seq = 0;

  void _onCatalogChanged() {
    if (q.trim().isNotEmpty) _runSearch(q, immediate: true);
  }

  void _onSearchRequest() {
    final req = AppState.searchRequest.value;
    if (req == null || req.isEmpty || !mounted) return;
    AppState.searchRequest.value = null;
    ctrl.text = req;
    setState(() {
      q = req;
      _kind = 'all';
      _region = 'all';
    });
    _runSearch(req, immediate: true);
  }

  @override
  void initState() {
    super.initState();
    Engine.catalog.addListener(_onCatalogChanged);
    AppState.searchRequest.addListener(_onSearchRequest);
    if (AppState.searchRequest.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onSearchRequest());
    }
  }

  void _runSearch(String query, {bool immediate = false}) {
    _debounce?.cancel();
    _peopleT?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _seq++;
      if (_results.isNotEmpty || _pending || _region != 'all') {
        setState(() {
          _results = _found = const [];
          _people = noPeople;
          _region = 'all';
          _pending = false;
        });
      }
      return;
    }
    final seq = ++_seq;
    if (!_pending) setState(() => _pending = true); // old results stay on screen until the new ones arrive
    Future<void> go() async {
      final found = await Problems.search(Engine.findAsync(trimmed));
      if (mounted && seq == _seq) {
        setState(() {
          _found = found;
          if (query != _peopleFor) _people = noPeople;
          _peopleFor = query;
          _results = mergePeople(trimmed, found, _people.titles);
          _pending = found.isEmpty; // an actor's name may still bring some
        });
        _peopleT = Timer(const Duration(milliseconds: 500), () async {
          try {
            await findPeople(Engine.catalog.value, trimmed, (h) {
              if (!mounted || seq != _seq) return;
              setState(() {
                _people = h;
                _results = mergePeople(trimmed, _found, h.titles);
              });
            });
          } finally {
            if (mounted && seq == _seq && _pending) setState(() => _pending = false);
          }
        });
      }
    }
    if (immediate) {
      unawaited(go());
    } else {
      _debounce = Timer(Duration(milliseconds: Engine.tv ? 160 : 70), () => unawaited(go()));
    }
  }

  bool _tvKeysOpen = true;
  bool _listening = false;

  void _setQuery(String v, {bool immediate = false, bool hideTvKeys = false}) {
    setState(() {
      q = v;
      if (hideTvKeys && AppState.tv) _tvKeysOpen = false;
    });
    _runSearch(v, immediate: immediate);
  }

  Future<void> _voiceSearch() async {
    setState(() => _listening = true);
    final alts = await listenForNames();
    if (!mounted) return;
    setState(() => _listening = false);
    if (alts.isEmpty) return;
    ctrl.text = alts.first;
    _setQuery(alts.first, immediate: true, hideTvKeys: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _peopleT?.cancel();
    Engine.catalog.removeListener(_onCatalogChanged);
    AppState.searchRequest.removeListener(_onSearchRequest);
    ctrl.dispose();
    super.dispose();
  }

  Widget _tvSearchHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Expanded(
              child: Pressable(
                radius: 14,
                ringInside: true,
                onTap: () => setState(() => _tvKeysOpen = !_tvKeysOpen),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.surface800,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _tvKeysOpen ? Colors.white24 : Colors.white12),
                  ),
                  child: Row(children: [
                    const Icon(Icons.search_rounded, size: 22, color: Colors.white70),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        q.isNotEmpty
                            ? q
                            : (_listening
                                ? t('Listening… say a movie or series', 'শুনছি… মুভি বা সিরিজের নাম বলুন')
                                : t('Movie, series, actor or year…', 'মুভি, সিরিজ, অভিনেতা বা সাল লিখুন…')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 16, color: q.isNotEmpty ? Colors.white : Colors.white54, fontWeight: q.isNotEmpty ? FontWeight.w600 : FontWeight.w400),
                      ),
                    ),
                    Icon(_tvKeysOpen ? Icons.keyboard_hide_rounded : Icons.keyboard_rounded, size: 20, color: Colors.white60),
                  ]),
                ),
              ),
            ),
            if (voiceAvailable) ...[
              const SizedBox(width: 8),
              Pressable(
                radius: 14,
                ringInside: true,
                onTap: _voiceSearch,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: _listening ? AppTheme.accent : AppTheme.surface800,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(children: [
                    const Icon(Icons.mic_rounded, size: 20, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(t('Voice', 'ভয়েস'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                  ]),
                ),
              ),
            ],
            if (q.isNotEmpty) ...[
              const SizedBox(width: 8),
              Pressable(
                radius: 14,
                ringInside: true,
                onTap: () {
                  ctrl.clear();
                  setState(() => _tvKeysOpen = true);
                  _setQuery('', immediate: true);
                },
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.surface800,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Icon(Icons.close_rounded, size: 20, color: Colors.white),
                ),
              ),
            ],
          ]),
          if (_tvKeysOpen) ...[
            const SizedBox(height: 8),
            TvKeyboard(
              controller: ctrl,
              onChanged: (v) => _setQuery(v),
              onDone: () => setState(() => _tvKeysOpen = false),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(children: [
      if (AppState.tv)
        _tvSearchHeader()
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: TextField(
            controller: ctrl,
            autofocus: false,
            textInputAction: TextInputAction.search,
            onChanged: (v) => _setQuery(v),
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              hintText: t('Movie, series, actor or year…', 'মুভি, সিরিজ, অভিনেতা বা সাল লিখুন…'),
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
            ? _Suggest(onPick: (v) => _setQuery((ctrl..text = v).text, immediate: true, hideTvKeys: true))
            : ValueListenableBuilder<bool>(
                valueListenable: Engine.building,
                builder: (_, building, __) {
                  // still searching, or the title list is still loading: show that, not "not found"
                  final working = _pending || building;
                  if (_results.isEmpty) {
                    return _NoResults(query: q.trim(), working: working, onPick: (v) => _setQuery((ctrl..text = v).text, immediate: true, hideTvKeys: true));
                  }
                  return Column(children: [
                    SizedBox(
                      height: 2,
                      child: working ? LinearProgressIndicator(minHeight: 2, color: AppTheme.accent, backgroundColor: Colors.transparent) : null,
                    ),
                    Expanded(child: _resultsView()),
                  ]);
                },
              ),
      ),
    ]);
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: SafeArea(
        bottom: false,
        child: AppState.tv
            ? Focus(
                // Also support physical USB / Bluetooth keyboards plugged into a TV
                onKeyEvent: (_, e) => tvKeyboardHandleHardwareKey(e, ctrl, (v) => _setQuery(v)),
                child: content,
              )
            : content,
      ),
    );
  }

  /// poster grid with result count, Movies / Series chips, Sort chips and dynamic Language/Region filter chips (#220)
  Widget _resultsView() {
    final movies = _results.where((x) => x.type != 'series').length;
    final series = _results.length - movies;
    final both = movies > 0 && series > 0;
    final byPerson = _people.titles.isNotEmpty;
    final kind = _kind == 'person' ? (byPerson ? 'person' : 'all') : (both ? _kind : 'all');
    final base = kind == 'person' ? _people.titles : kind == 'all' ? _results : _results.where((x) => (x.type == 'series') == (kind == 'series')).toList();

    // Only show language/region chips that actually have matches in the current results.
    final regionChips = <(String, String, String, int)>[];
    for (final (cat, en, bn) in _regions) {
      final cnt = base.where((x) => x.categories.contains(cat)).length;
      if (cnt > 0) regionChips.add((cat, en, bn, cnt));
    }
    final activeRegion = _region != 'all' && regionChips.any((r) => r.$1 == _region) ? _region : 'all';
    final filtered = activeRegion == 'all' ? base : base.where((x) => x.categories.contains(activeRegion)).toList();

    final shown = List<Title>.from(filtered);
    if (_sort == 'newest') {
      shown.sort((a, b) {
        final y = (b.year ?? 0).compareTo(a.year ?? 0);
        if (y != 0) return y;
        final add = (b.addedAt ?? 0).compareTo(a.addedAt ?? 0);
        if (add != 0) return add;
        return b.sources.length.compareTo(a.sources.length);
      });
    } else if (_sort == 'rating') {
      shown.sort((a, b) {
        final r = (b.meta?.rating ?? 0).compareTo(a.meta?.rating ?? 0);
        if (r != 0) return r;
        return (b.year ?? 0).compareTo(a.year ?? 0);
      });
    } else if (_sort == 'popular') {
      shown.sort((a, b) {
        final h = b.hits.compareTo(a.hits);
        if (h != 0) return h;
        final s = b.sources.length.compareTo(a.sources.length);
        if (s != 0) return s;
        return (b.meta?.rating ?? 0).compareTo(a.meta?.rating ?? 0);
      });
    }

    final n = _results.length;
    final shownN = shown.length;
    return PosterGrid(
      key: ValueKey('results-$kind-$activeRegion-$_sort'),
      items: shown,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
              Text(
                activeRegion != 'all'
                    ? t('$shownN of $n', '${bnNum(shownN)} / ${bnNum(n)}')
                    : n >= 60
                        ? t('Best 60 matches', 'সেরা ৬০টা মিল')
                        : t('$n ${n == 1 ? 'result' : 'results'}', '${bnNum(n)}টা পাওয়া গেছে'),
                style: const TextStyle(color: Colors.white60, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              if (both || byPerson)
                for (final (id, en, bn, c) in [('all', 'All', 'সব', n), if (byPerson) ('person', '👤 ${_people.name}', '👤 ${_people.name}', _people.titles.length), if (both) ('movie', 'Movies', 'মুভি', movies), if (both) ('series', 'Series', 'সিরিজ', series)])
                  ChoiceChip(
                    label: Text('${t(en, bn)} ${bnNum(c)}'),
                    selected: kind == id,
                    onSelected: (_) => setState(() => _kind = id),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    side: BorderSide.none,
                    backgroundColor: ink700,
                    selectedColor: AppTheme.accent,
                  ),
            ]),
            if (shownN > 1) ...[
              const SizedBox(height: 6),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 6, children: [
                Text(t('Sort:', 'সাজান:'), style: const TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600)),
                for (final (id, en, bn) in _sorts)
                  ChoiceChip(
                    label: Text(t(en, bn), style: const TextStyle(fontSize: 12)),
                    selected: _sort == id,
                    onSelected: (_) => setState(() => _sort = id),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    showCheckmark: false,
                    side: BorderSide.none,
                    backgroundColor: ink700,
                    selectedColor: AppTheme.accent,
                  ),
              ]),
            ],
            if (regionChips.length > 1 || activeRegion != 'all') ...[
              const SizedBox(height: 6),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 6, children: [
                if (activeRegion != 'all')
                  ChoiceChip(
                    label: Text(t('All regions', 'সব ভাষা'), style: const TextStyle(fontSize: 12)),
                    selected: false,
                    onSelected: (_) => setState(() => _region = 'all'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    showCheckmark: false,
                    side: BorderSide.none,
                    backgroundColor: ink700,
                  ),
                for (final (cat, en, bn, c) in regionChips)
                  ChoiceChip(
                    label: Text('${t(en, bn)} ${bnNum(c)}', style: const TextStyle(fontSize: 12)),
                    selected: activeRegion == cat,
                    onSelected: (_) => setState(() => _region = activeRegion == cat ? 'all' : cat),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    showCheckmark: false,
                    side: BorderSide.none,
                    backgroundColor: ink700,
                    selectedColor: AppTheme.accent,
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

/// Nothing matched: say why, instead of a bare "Nothing found".
/// While servers are still being checked, results can still arrive, so show that (they appear by themselves).
class _NoResults extends StatelessWidget {
  const _NoResults({required this.query, required this.onPick, this.working = false});
  final String query;
  /// the search (or the title list) is still loading
  final bool working;
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<EngineStatus>(
        valueListenable: Engine.status,
        builder: (_, st, __) {
          final busy = working || st.busy;
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (busy) const LoaderRing() else const Icon(Icons.search_off_rounded, size: 54, color: Colors.white30),
                  const SizedBox(height: 16),
                  Text(
                    busy ? t('Still looking for “$query”…', '“$query” খোঁজা চলছে…') : t('“$query” isn’t on your servers yet', '“$query” আপনার সার্ভারে এখনো নেই'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    busy
                        ? (st.busy && st.total > 0
                            ? t('Checking servers ${st.done}/${st.total}. Results show up here by themselves.', 'সার্ভার যাচাই হচ্ছে ${bnNum(st.done)}/${bnNum(st.total)}। পাওয়া গেলে এখানেই চলে আসবে।')
                            : t('New titles are loading. Results show up here by themselves.', 'নতুন মুভি লোড হচ্ছে। পাওয়া গেলে এখানেই চলে আসবে।'))
                        : t('Janala only shows what the servers on your internet have. Try the English name, a shorter word, the year, or an actor / director.',
                            'আপনার ইন্টারনেটের সার্ভারে যা আছে জানালা শুধু তা-ই দেখায়। ইংরেজি নাম, ছোট শব্দ, সাল বা অভিনেতা/পরিচালকের নাম দিয়ে চেষ্টা করুন।'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white54, fontSize: 13.5, height: 1.35),
                  ),
                  if (!busy && query.contains(' ')) ...[
                    const SizedBox(height: 14),
                    ActionChip(label: Text(query.split(' ').first), onPressed: () => onPick(query.split(' ').first), backgroundColor: ink700, side: BorderSide.none),
                  ],
                ]),
              ),
            ),
          );
        },
      );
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
