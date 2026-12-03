import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core.dart';
import 'live.dart';
import 'widgets.dart';

const genres = ['Bangla', 'Hindi', 'English', 'South Indian', 'Dual Audio', 'Korean', 'Animation', 'Anime', 'Action', 'Thriller', 'Comedy', 'Horror', 'Documentary', 'Foreign', '4K'];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  bool railOpen = false;
  final hero = ValueNotifier<Meta?>(null);
  final rail = List.generate(6, (_) => FocusNode());
  Timer? _deb;

  @override
  void dispose() {
    _deb?.cancel();
    for (final n in rail) {
      n.dispose();
    }
    super.dispose();
  }

  // the banner follows the remote, but waits until it stops moving (no image reload per step)
  void _focusMeta(Meta m) {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 220), () => hero.value = m);
  }

  void _first(Meta m) => hero.value ??= m;

  void _select(int i) {
    if (i == tab) return;
    hero.value = null;
    setState(() => tab = i);
  }

  List<(IconData, String)> get _tabs => [
        (Icons.home_rounded, t('Home', 'হোম')),
        (Icons.movie_rounded, t('Movies', 'মুভি')),
        (Icons.video_library_rounded, t('Series', 'সিরিজ')),
        (Icons.live_tv_rounded, t('Live TV', 'লাইভ টিভি')),
        (Icons.search_rounded, t('Search', 'খুঁজুন')),
        (Icons.settings_rounded, t('Settings', 'সেটিংস')),
      ];

  CatalogRow _row(String title, String type, String id, {String? genre, bool wide = false}) {
    final url = Api.catalogUrl(type, id, genre: genre);
    return CatalogRow(key: ValueKey(url), title: title, url: url, wide: wide, onFocus: _focusMeta, onLoaded: _first);
  }

  Widget _rows(List<Widget> rows) => Column(children: [
        _Hero(hero: hero),
        Expanded(child: ListView(cacheExtent: 500, padding: const EdgeInsets.only(bottom: 40), children: rows)),
      ]);

  /// a row from the static file: placeholders while loading, nothing if the list is empty
  CatalogRow _fixed(String title, Map<String, List<Meta>>? rows, String id, {bool wide = false}) =>
      CatalogRow(key: ValueKey('f:$id'), title: title, items: rows?[id], wide: wide, onFocus: _focusMeta, onLoaded: _first);

  Widget _content() {
    switch (tab) {
      case 0:
        return ValueListenableBuilder<int>(
          valueListenable: App.changed,
          builder: (_, v, __) {
            final cw = Progress.list().map(Meta.fromJson).toList();
            final cont = [
              if (cw.isNotEmpty) CatalogRow(key: ValueKey('cw$v'), title: t('Continue watching', 'চালিয়ে যান'), items: cw, onFocus: _focusMeta, onLoaded: _first),
            ];
            final titles = [
              ('movie-trending', 'movie', 'janala-trending', t('Trending movies', 'ট্রেন্ডিং মুভি')),
              ('movie-new', 'movie', 'janala-new', t('New movies', 'নতুন মুভি')),
              ('series-trending', 'series', 'janala-trending', t('Trending series', 'ট্রেন্ডিং সিরিজ')),
              ('series-new', 'series', 'janala-new', t('New series', 'নতুন সিরিজ')),
              ('tv', 'tv', 'janala-tv', t('Live TV', 'লাইভ টিভি')),
            ];
            return BundleView(
              file: 'home.json',
              build: (_, rows, fallback) => _rows([
                ...cont,
                for (final x in titles)
                  fallback ? _row(x.$4, x.$2, x.$3, wide: x.$1 == 'tv') : _fixed(x.$4, rows, x.$1, wide: x.$1 == 'tv'),
              ]),
            );
          },
        );
      case 1:
      case 2:
        final type = tab == 1 ? 'movie' : 'series';
        return BundleView(
          file: '$type.json',
          build: (_, rows, fallback) => _rows([
            for (final g in genres) fallback ? _row(g, type, 'janala-new', genre: g) : _fixed(g, rows, g),
          ]),
        );
      case 3:
        return const LiveView();
      case 4:
        return const SearchView();
      default:
        return const SettingsView();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    // Retry rebuilds the open tab, so every row loads again
    final body = ValueListenableBuilder<int>(
      valueListenable: App.reload,
      builder: (_, r, __) => Column(children: [
        if (tab != 5) const RetryBar(),
        Expanded(child: KeyedSubtree(key: ValueKey('$tab:$r'), child: _content())),
      ]),
    );
    if (!App.tv) {
      return PopScope(
        canPop: tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _select(0);
        },
        child: Scaffold(
          body: SafeArea(bottom: false, child: body),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: _select,
            height: 64,
            backgroundColor: Colors.black,
            indicatorColor: const Color(0x55E50914),
            destinations: [for (final x in tabs) NavigationDestination(icon: Icon(x.$1), label: x.$2)],
          ),
        ),
      );
    }
    // TV: Back → side menu → Home tab → leave the app
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!railOpen) {
          rail[tab].requestFocus();
        } else if (tab != 0) {
          _select(0);
          rail[0].requestFocus();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(body: Row(children: [_rail(tabs), Expanded(child: body)])),
    );
  }

  Widget _rail(List<(IconData, String)> tabs) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (v) => setState(() => railOpen = v),
        child: ClipRect(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: railOpen ? 230 : 84,
            color: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 0, 28),
                child: Text(railOpen ? 'Janala' : 'J',
                    maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: const TextStyle(color: accent, fontSize: 28, fontWeight: FontWeight.w900)),
              ),
              for (var i = 0; i < tabs.length; i++)
                TvFocus(
                  focusNode: rail[i],
                  onTap: () => _select(i),
                  builder: (c, f) => Container(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(color: f ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                    child: Row(children: [
                      Icon(tabs[i].$1, size: 26, color: f ? Colors.black : (i == tab ? accent : Colors.white70)),
                      if (railOpen) ...[
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(tabs[i].$2,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: f ? Colors.black : Colors.white)),
                        ),
                      ],
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.hero});
  final ValueNotifier<Meta?> hero;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height * (App.tv ? 0.42 : 0.3);
    return SizedBox(
      height: h,
      child: ValueListenableBuilder<Meta?>(
        valueListenable: hero,
        builder: (c, m, _) {
          if (m == null) return const SizedBox.expand();
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: GestureDetector(
              key: ValueKey(m.id),
              onTap: App.tv ? null : () => openMeta(c, [m], 0),
              child: Stack(fit: StackFit.expand, children: [
                if (m.background != null && m.type != 'tv')
                  Align(
                    alignment: Alignment.topRight,
                    child: FractionallySizedBox(
                      widthFactor: App.tv ? 0.72 : 1,
                      heightFactor: 1,
                      child: Img(m.background, w: double.infinity, h: double.infinity, cacheW: 1280),
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [bg, Color(0xB307070A), Color(0x0007070A)], stops: [0.25, 0.5, 0.85])),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [bg, Color(0x0007070A)], stops: [0, 0.45]),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, 20, pad, 6),
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: App.tv ? 38 : 26, fontWeight: FontWeight.w800, height: 1.15)),
                        const SizedBox(height: 8),
                        Text([typeLabel(m.type), if (m.info != null) m.info!].join('  ·  '), style: const TextStyle(color: Colors.white70, fontSize: 14)),
                        if (m.description != null) ...[
                          const SizedBox(height: 8),
                          Text(m.description!,
                              maxLines: App.tv ? 3 : 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.4)),
                        ],
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class SearchView extends StatefulWidget {
  const SearchView({super.key});

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final ctl = TextEditingController();
  Timer? deb;
  String q = '';

  @override
  void dispose() {
    deb?.cancel();
    ctl.dispose();
    super.dispose();
  }

  void _typed(String v) {
    deb?.cancel();
    deb = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => q = v.trim());
    });
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, App.tv ? 40 : 16, pad, 8),
          child: TextField(
            controller: ctl,
            autofocus: true,
            onChanged: _typed,
            textInputAction: TextInputAction.search,
            // keyboard "Search" → drop focus so the first result takes it (remote can move on)
            onSubmitted: (v) {
              deb?.cancel();
              setState(() => q = v.trim());
              FocusManager.instance.primaryFocus?.unfocus();
            },
            style: const TextStyle(fontSize: 20),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: t('Search movies & series', 'মুভি বা সিরিজ খুঁজুন'),
              filled: true,
              fillColor: Colors.white10,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white, width: 2)),
            ),
          ),
        ),
        Expanded(
          child: q.length < 2
              ? Center(child: Text(t('Type at least 2 letters', 'অন্তত ২টি অক্ষর লিখুন'), style: const TextStyle(color: Colors.white54)))
              // the title index is one static file: searching it costs the server nothing
              : BundleView(
                  file: 'search.json',
                  build: (_, rows, fallback) {
                    if (fallback) {
                      return ListView(children: [
                        CatalogRow(key: ValueKey('m:$q'), title: t('Movies', 'মুভি'), url: Api.catalogUrl('movie', 'janala-new', search: q), keep: false),
                        CatalogRow(key: ValueKey('s:$q'), title: t('Series', 'সিরিজ'), url: Api.catalogUrl('series', 'janala-new', search: q), keep: false),
                      ]);
                    }
                    final all = rows?['all'];
                    List<Meta>? hits(String type) => all == null ? null : _match(all.where((m) => m.type == type), q);
                    final m = hits('movie'), s = hits('series');
                    if (m != null && s != null && m.isEmpty && s.isEmpty) {
                      return Center(child: Text(t('Nothing found for "$q"', '"$q" পাওয়া যায়নি'), style: const TextStyle(color: Colors.white54)));
                    }
                    return ListView(children: [
                      CatalogRow(key: ValueKey('m:$q:${all == null}'), title: t('Movies', 'মুভি'), items: m),
                      CatalogRow(key: ValueKey('s:$q:${all == null}'), title: t('Series', 'সিরিজ'), items: s),
                    ]);
                  },
                ),
        ),
      ]);
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0980-\u09ff]+'), ' ').trim();

/// titles whose name has every typed word; names starting with the text first
List<Meta> _match(Iterable<Meta> list, String q) {
  final n = _norm(q);
  final words = n.split(' ').where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return [];
  final out = <(int, Meta)>[];
  for (final m in list) {
    final name = _norm(m.name);
    if (words.every(name.contains)) out.add((name.startsWith(n) ? 0 : 1, m));
    if (out.length >= 400) break;
  }
  out.sort((a, b) => a.$1 - b.$1);
  return out.take(60).map((e) => e.$2).toList();
}

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) => ListView(padding: EdgeInsets.fromLTRB(pad, App.tv ? 48 : 20, pad, 40), children: [
        Text(t('Settings', 'সেটিংস'), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
        const SizedBox(height: 24),
        Text(t('Language', 'ভাষা'), style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 12, children: [
          Pill(icon: Icons.translate_rounded, label: 'English', primary: App.lang.value == 'en', onTap: () => App.setLang('en')),
          Pill(icon: Icons.translate_rounded, label: 'বাংলা', primary: App.lang.value == 'bn', onTap: () => App.setLang('bn')),
        ]),
        const SizedBox(height: 32),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Text(
            t('Janala Next is the new, faster Janala (beta). Movies, series and live TV come from servers that work on your internet (ISP).',
                'Janala Next হলো নতুন, দ্রুত জানালা (বেটা)। মুভি, সিরিজ আর লাইভ টিভি আসে আপনার ইন্টারনেটে (ISP) চলা সার্ভার থেকে।'),
            style: const TextStyle(color: Colors.white60, height: 1.5),
          ),
        ),
      ]);
}
