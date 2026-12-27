/// Channels while live TV plays: categories + channel logos.
///  • portrait: under the picture, a grid you scroll with your thumb
///  • landscape: a see-through strip at the bottom of the picture, swiped left / right
/// The playing channel is marked LIVE; tapping another switches to it.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;

import '../../../../core/chan_match.dart';
import '../../../../core/types.dart';
import '../../../../engine/channel_health.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/live_switch.dart';
import '../../../../engine/sync.dart';
import '../../../../ui/app.dart';
import '../../../../ui/view_prefs.dart';
import 'channel_search.dart';
import '../../domain/channel_logo.dart';
import '../../domain/live_cats.dart';
import 'live_cat_chip.dart';
import 'tv_side_list.dart';
import '../../../../ui/widgets.dart';

class LiveGuide extends StatefulWidget {
  const LiveGuide({super.key, required this.playingId, required this.onPick, this.strip = false, this.compact = false, this.onTouch, this.playingFocus, this.initialGroup, this.trailing});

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

  /// strip on a phone: one line of categories (search folded into a button) and small logos, so the picture stays free
  final bool compact;

  /// the viewer is using the guide (keep the controls up)
  final VoidCallback? onTouch;
  @override
  State<LiveGuide> createState() => LiveGuideState();
}

class LiveGuideState extends State<LiveGuide> {
  String group = '';
  List<String> query = const [];
  Set<String> _favKeys = {};
  final _row = ScrollController();
  bool _searching = false; // compact: the search box is open, in the categories' place

  String _chanKey(Channel c) => liveKey(c);

  /// hearts changed on a linked device
  void _onFavsSynced() {
    if (mounted) setState(() => _favKeys = (Engine.prefs.getStringList('live:favs') ?? const []).toSet());
  }

  /// the ♥ in the player's top bar: the channel on screen
  void toggleFav(Channel c) => _toggleFav(c);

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
      if (now != null) group = liveInfo(now).cats.first;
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

  double get _tileW => widget.compact ? 88 : 112;

  List<Channel>? _from, _ordered;

  /// same order as the Live TV page; sorted once per channel list
  List<Channel> _all() {
    final now = Engine.channels.value;
    if (!identical(_from, now)) {
      _from = now;
      _ordered = liveOrder(now, speed: ChannelHealth.speed);
    }
    return ViewPrefs.liveChannels(_ordered!);
  }

  List<Channel> _list() => channelsOf(openTab);

  // ── for the TV's side list ──
  /// the chips' order; '' = all
  List<String> get tabs {
    final cats = {for (final c in _all()) ...liveInfo(c).cats}.difference(ViewPrefs.liveHidden.value).toList();
    return ['', '__fav__', ...cats..sort((a, b) => liveCatRank(a) - liveCatRank(b))];
  }

  String get openTab => query.isEmpty ? group : TvSideList.search;
  bool isFav(Channel c) => _favKeys.contains(_chanKey(c));
  List<Channel> channelsOf(String g) {
    final all = _all();
    if (g == TvSideList.search) return searchByName<Channel>(all, (c) => c.name, query);
    if (g == '__fav__') return _favChannels(all);
    if (g.isEmpty) return all;
    final list = all.where((c) => liveInfo(c).cats.contains(g)).toList();
    return list.isEmpty ? all : list;
  }

  void openGroup(String g) {
    if (g != TvSideList.search && g != openTab) {
      setState(() {
        group = g;
        query = const [];
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToPlaying();
    });
  }

  /// ⏮ ⏭ in the player (#173): the channel [by] places further in the open list; copies of one channel count once
  void step(int by) {
    final next = stepChannel(_list(), widget.playingId, by);
    if (next == null || next.id == widget.playingId) return;
    widget.onPick(next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToPlaying();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Channel>>(
      valueListenable: Engine.channels,
      builder: (context, raw, _) {
        final all = ViewPrefs.liveChannels(raw);
        final counts = <String, int>{};
        var works = 0; // checked, and plays on this internet: only these are counted
        for (final c in all) {
          final ok = ChannelHealth.playsHere(c) ? 1 : 0;
          works += ok;
          for (final g in liveInfo(c).cats) {
            if (!ViewPrefs.liveHidden.value.contains(g)) counts[g] = (counts[g] ?? 0) + ok;
          }
        }
        final cats = counts.keys.toList()..sort((a, b) => liveCatRank(a) - liveCatRank(b)); // same chips as the Live TV page
        final favCount = _favChannels(all).length;
        final list = _list();
        final chips = SizedBox(
          height: widget.compact ? 42 : 52, // room above for the count badges
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: widget.strip ? 4 : 12),
            children: [
              for (final g in ['', '__fav__', ...cats])
                Padding(
                  padding: widget.compact ? const EdgeInsets.only(right: 13, top: 9, bottom: 3) : const EdgeInsets.only(right: 17, top: 11, bottom: 4),
                  child: LiveCatChip(
                    id: g,
                    count: g.isEmpty ? works : g == '__fav__' ? favCount : counts[g]!,
                    on: group == g,
                    glass: widget.strip,
                    small: widget.compact,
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
              compact: widget.compact,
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
                  height: widget.compact ? 66 : 104,
                  child: ListView.builder(
                    controller: _row,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    itemCount: list.length,
                    itemExtent: _tileW,
                    itemBuilder: (_, i) => Padding(padding: EdgeInsets.only(right: widget.compact ? 8 : 10), child: tile(list[i])),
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
              autofocus: widget.compact,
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
        if (widget.compact) {
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _RoundIcon(
                icon: _searching ? Icons.close_rounded : Icons.search_rounded,
                tooltip: _searching ? t('Close search', 'খোঁজা বন্ধ করুন') : t('Search channels', 'চ্যানেল খুঁজুন'),
                onTap: () {
                  widget.onTouch?.call();
                  setState(() {
                    _searching = !_searching;
                    query = const [];
                  });
                },
              ),
              const SizedBox(width: 6),
              Expanded(child: _searching ? Align(alignment: Alignment.centerLeft, child: bar) : chips),
            ]),
            const SizedBox(height: 4),
            body,
          ]);
        }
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

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // a finger needs more room than the circle shows
          child: SizedBox(
            width: 42,
            height: 42,
            child: Center(
              child: Container(
                width: 30,
                height: 30,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                ),
                child: Icon(icon, size: 17, color: Colors.white),
              ),
            ),
          ),
        ),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.c, required this.playing, required this.onTap, this.glass = false, this.compact = false, this.focusNode, this.isFav = false, this.onToggleFav});
  final FocusNode? focusNode;
  final Channel c;
  final bool playing, glass, compact, isFav;
  final VoidCallback onTap;
  final VoidCallback? onToggleFav;
  @override
  Widget build(BuildContext context) {
    // a playlist's stamp ("IPTV NETWORK" on every channel) is no logo: the channel's name instead
    final own = realLogo(c, genericLogos(Engine.channels.value));
    final logo = own == null
        ? Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 2 : 4),
            child: Text(tileName(c.name),
                maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.black87, fontSize: compact ? 10.5 : 12.5, fontWeight: FontWeight.w900, height: 1.1)),
          )
        : CachedNetworkImage(imageUrl: own, fit: BoxFit.contain, errorWidget: (_, __, ___) => Icon(Icons.live_tv_rounded, size: compact ? 20 : 30, color: Colors.black38));
    if (compact) {
      // no box around it: just the logo and its name. The red ring is the channel on screen.
      return GestureDetector(
        onLongPress: onToggleFav,
        child: Pressable(
          radius: 9,
          ringInside: true,
          focusNode: focusNode,
          onTap: onTap,
          child: Column(children: [
            Expanded(
              child: Stack(children: [
                Positioned.fill(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: own == null ? 0 : 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: playing ? 1 : 0.92),
                      borderRadius: BorderRadius.circular(9),
                      border: playing ? Border.all(color: brand, width: 2.5) : null,
                    ),
                    child: Center(child: logo),
                  ),
                ),
                if (isFav) const Positioned(right: 4, top: 4, child: Icon(Icons.favorite_rounded, size: 11, color: Color(0xFFE11D48))),
              ]),
            ),
            const SizedBox(height: 3),
            Text(
              c.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                height: 1.2,
                fontWeight: playing ? FontWeight.w800 : FontWeight.w600,
                color: playing ? Colors.white : Colors.white.withValues(alpha: 0.8),
                shadows: const [Shadow(blurRadius: 4)],
              ),
            ),
          ]),
        ),
      );
    }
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
