/// Channels while live TV plays: categories + channel logos.
///  • portrait: under the picture, a grid you scroll with your thumb
///  • landscape: a see-through strip at the bottom of the picture, swiped left / right
/// The playing channel is marked LIVE; tapping another switches to it.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;

import '../../../../core/chan_match.dart';
import '../../../../core/types.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/sync.dart';
import '../../../../ui/app.dart';
import '../../../../ui/view_prefs.dart';
import 'channel_search.dart';
import '../../domain/channel_logo.dart';
import '../../../../ui/widgets.dart';

class LiveGuide extends StatefulWidget {
  const LiveGuide({super.key, required this.playingId, required this.onPick, this.strip = false, this.onTouch, this.playingFocus, this.initialGroup, this.trailing});

  /// the TV remote lands here (the playing channel) when it comes down into the guide
  final FocusNode? playingFocus;

  /// strip only: extra controls on the search-box row, right side (the player's options)
  final Widget? trailing;

  /// optional starting category (e.g. '__fav__' when opened from Live TV Favourites)
  final String? initialGroup;

  /// id of the channel on screen
  final String playingId;
  final void Function(Channel c) onPick;

  /// true: one row over the picture (landscape); false: a grid under it (portrait)
  final bool strip;

  /// the viewer is using the guide (keep the controls up)
  final VoidCallback? onTouch;
  @override
  State<LiveGuide> createState() => _LiveGuideState();
}

class _LiveGuideState extends State<LiveGuide> {
  String group = '';
  List<String> query = const [];
  Set<String> _favKeys = {};
  final _row = ScrollController();

  static final _leadNumRe = RegExp(r'^\s*\d+[\s.\-_:)\]]+');
  static final _parenRe = RegExp(r'\([^)]*\)|\[[^\]]*\]');
  static final _noiseRe = RegExp(r'\b(hd|fhd|uhd|sd|4k|720p|1080p|live|bd|backup|server|tv)\b', caseSensitive: false);
  static final _keepRe = RegExp(r'[^a-z0-9\u0980-\u09ff]');

  String _chanKey(Channel c) {
    final cleaned = c.name
        .toLowerCase()
        .replaceFirst(_leadNumRe, '')
        .replaceAll(_parenRe, ' ')
        .replaceAll(_noiseRe, ' ')
        .replaceAll(_keepRe, '');
    if (cleaned.isNotEmpty) return cleaned;
    final fb = c.name.toLowerCase().replaceAll(_keepRe, '');
    return fb.isNotEmpty ? fb : c.id;
  }

  /// hearts changed on a linked device
  void _onFavsSynced() {
    if (mounted) setState(() => _favKeys = (Engine.prefs.getStringList('live:favs') ?? const []).toSet());
  }

  void _toggleFav(Channel c) {
    final k = _chanKey(c);
    final next = Set<String>.from(_favKeys);
    final added = next.add(k);
    if (!added) next.remove(k);
    setState(() => _favKeys = next);
    Engine.prefs.setStringList('live:favs', next.toList());
    SyncEngine.pushSoon();
    toast(
      context,
      added
          ? t('Added ${c.name} to Favourites ♥', '${c.name} পছন্দের তালিকায় যোগ হয়েছে ♥')
          : t('Removed ${c.name} from Favourites', '${c.name} পছন্দের তালিকা থেকে সরানো হয়েছে'),
    );
  }

  String _cat(Channel c) => c.category?.trim().isNotEmpty == true ? c.category!.trim() : t('Other', 'অন্যান্য');

  List<Channel> _favChannels(List<Channel> all) {
    final byKey = <String, Channel>{};
    for (final c in all) {
      final k = _chanKey(c);
      if (!_favKeys.contains(k)) continue;
      if (!byKey.containsKey(k) || c.id == widget.playingId) {
        byKey[k] = c;
      }
    }
    return byKey.values.toList();
  }

  @override
  void initState() {
    super.initState();
    _favKeys = (Engine.prefs.getStringList('live:favs') ?? const []).toSet();
    SyncEngine.liveFavsChanged.addListener(_onFavsSynced);
    if (widget.initialGroup != null && widget.initialGroup!.isNotEmpty) {
      group = widget.initialGroup!;
    } else {
      // open on the playing channel's category, scrolled to it
      final now = Engine.channels.value.where((c) => c.id == widget.playingId).firstOrNull;
      if (now != null) group = _cat(now);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToPlaying());
  }

  @override
  void dispose() {
    SyncEngine.liveFavsChanged.removeListener(_onFavsSynced);
    _row.dispose();
    super.dispose();
  }

  void _scrollToPlaying() {
    if (!widget.strip || !_row.hasClients) return;
    final i = _list().indexWhere((c) => c.id == widget.playingId);
    if (i < 0) return;
    final x = (i * _tileW - (MediaQuery.of(context).size.width - _tileW) / 2).clamp(0.0, _row.position.maxScrollExtent);
    _row.animateTo(x, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  static const _tileW = 112.0;

  List<Channel> _list() {
    final all = ViewPrefs.liveChannels(Engine.channels.value);
    if (query.isNotEmpty) return searchByName<Channel>(all, (c) => c.name, query);
    if (group == '__fav__') return _favChannels(all);
    return group.isEmpty ? all : all.where((c) => _cat(c) == group).toList();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Channel>>(
      valueListenable: Engine.channels,
      builder: (context, raw, _) {
        final all = ViewPrefs.liveChannels(raw);
        final counts = <String, int>{};
        for (final c in all) {
          counts[_cat(c)] = (counts[_cat(c)] ?? 0) + 1;
        }
        final cats = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
        final favCount = _favChannels(all).length;
        final list = _list();
        final chips = SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: widget.strip ? 4 : 12),
            children: [
              for (final g in ['', '__fav__', ...cats])
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                  child: _Chip(
                    label: g.isEmpty
                        ? t('All (${all.length})', 'সব (${bnNum(all.length)})')
                        : g == '__fav__'
                            ? (favCount > 0 ? t('♥ Favourites ($favCount)', '♥ পছন্দের (${bnNum(favCount)})') : t('♥ Favourites', '♥ পছন্দের'))
                            : g,
                    on: group == g,
                    glass: widget.strip,
                    fav: g == '__fav__',
                    onTap: () {
                      widget.onTouch?.call();
                      setState(() => group = g);
                      if (_row.hasClients) _row.jumpTo(0);
                    },
                  ),
                ),
            ],
          ),
        );
        Widget tile(Channel c) => _Tile(
              c: c,
              playing: c.id == widget.playingId,
              isFav: _favKeys.contains(_chanKey(c)),
              focusNode: c.id == widget.playingId ? widget.playingFocus : null,
              glass: widget.strip,
              onTap: () {
                widget.onTouch?.call();
                if (c.id != widget.playingId) widget.onPick(c);
              },
              onToggleFav: () {
                widget.onTouch?.call();
                _toggleFav(c);
              },
            );
        final body = NotificationListener<ScrollNotification>(
          onNotification: (_) {
            widget.onTouch?.call();
            return false;
          },
          child: widget.strip
              ? SizedBox(
                  height: 104,
                  child: ListView.builder(
                    controller: _row,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    itemCount: list.length,
                    itemExtent: _tileW,
                    itemBuilder: (_, i) => Padding(padding: const EdgeInsets.only(right: 10), child: tile(list[i])),
                  ),
                )
              : GridView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 116, childAspectRatio: 0.92, crossAxisSpacing: 10, mainAxisSpacing: 10),
                  itemCount: list.length,
                  itemBuilder: (_, i) => tile(list[i]),
                ),
        );
        final bar = Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.strip ? 4 : 12),
          child: SizedBox(
            width: widget.strip ? 420 : double.infinity,
            child: ChannelSearchBar(
              glass: widget.strip,
              onTouch: widget.onTouch,
              onChanged: (q) {
                setState(() => query = q);
                if (_row.hasClients) _row.jumpTo(0);
              },
              // a spoken name plays the best match straight away
              onSpoken: () {
                final hit = _list();
                if (hit.isNotEmpty && hit.first.id != widget.playingId) widget.onPick(hit.first);
              },
              onSubmit: () {
                final hit = _list();
                if (hit.isNotEmpty && hit.first.id != widget.playingId) widget.onPick(hit.first);
              },
            ),
          ),
        );
        return Column(mainAxisSize: widget.strip ? MainAxisSize.min : MainAxisSize.max, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.strip && widget.trailing != null)
            Row(children: [
              Expanded(child: Align(alignment: Alignment.centerLeft, child: bar)),
              const SizedBox(width: 12),
              widget.trailing!,
            ])
          else if (widget.strip)
            Align(alignment: Alignment.centerLeft, child: bar)
          else
            bar,
          const SizedBox(height: 6),
          if (query.isEmpty) chips,
          const SizedBox(height: 6),
          if (widget.strip) body else Expanded(child: body),
        ]);
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap, this.glass = false, this.fav = false});
  final String label;
  final bool on, glass, fav;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: on ? (fav ? const Color(0xFFE11D48) : brand) : (glass ? Colors.black.withValues(alpha: 0.45) : ink700),
        shape: StadiumBorder(side: BorderSide(color: on ? Colors.white : Colors.white.withValues(alpha: glass ? 0.25 : 0.08))),
        child: Pressable(
          radius: 22,
          ringInside: true,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(child: Text(label, style: TextStyle(fontSize: 13.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: Colors.white))),
          ),
        ),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.c, required this.playing, required this.onTap, this.glass = false, this.focusNode, this.isFav = false, this.onToggleFav});
  final FocusNode? focusNode;
  final Channel c;
  final bool playing, glass, isFav;
  final VoidCallback onTap;
  final VoidCallback? onToggleFav;
  @override
  Widget build(BuildContext context) {
    // a playlist's stamp ("IPTV NETWORK" on every channel) is no logo: the channel's name instead
    final own = realLogo(c, genericLogos(Engine.channels.value));
    final logo = own == null
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(tileName(c.name),
                maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black87, fontSize: 12.5, fontWeight: FontWeight.w900, height: 1.1)),
          )
        : CachedNetworkImage(imageUrl: own, fit: BoxFit.contain, errorWidget: (_, __, ___) => const Icon(Icons.live_tv_rounded, size: 30, color: Colors.black38));
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: playing ? brand.withValues(alpha: 0.9) : (glass ? Colors.black.withValues(alpha: 0.5) : ink800),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: playing ? brand : Colors.white.withValues(alpha: glass ? 0.18 : 0.06), width: playing ? 2.5 : 1),
        boxShadow: playing ? [BoxShadow(color: brand.withValues(alpha: 0.55), blurRadius: 14)] : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: Pressable(
          radius: 12,
          ringInside: true,
          focusNode: focusNode,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(children: [
              Expanded(
                child: Stack(children: [
                  Positioned.fill(
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                      child: logo,
                    ),
                  ),
                  if (playing)
                    Positioned(
                      left: 3,
                      top: 3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(4)),
                        child: const Text('● LIVE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white)),
                      ),
                    ),
                  if (onToggleFav != null && (!AppState.tv || isFav))
                    Positioned(
                      right: 3,
                      top: 3,
                      child: MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: AppState.tv ? null : onToggleFav,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: isFav ? const Color(0xFFE11D48) : Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            size: 11.5,
                            color: Colors.white,
                          ),
                        ),
                      )),
                    ),
                ]),
              ),
              const SizedBox(height: 5),
              Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white)),
            ]),
          ),
        ),
      ),
    );
  }
}
