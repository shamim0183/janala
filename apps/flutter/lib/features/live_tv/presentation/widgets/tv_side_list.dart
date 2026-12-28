/// TV: the channels of a category at the right edge while the picture goes on. The remote's ↑ ↓ change the channel, a long
/// press runs far down the list, ← → change the category. Same rules as Normal Janala (TvSideList.tsx, sideSteps.ts).
library;

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;

import '../../../../core/types.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/live_switch.dart';
import '../../../../ui/app.dart';
import '../../../../ui/widgets.dart';
import '../../domain/channel_logo.dart';
import '../../domain/live_cats.dart';

/// a held button starts one by one, then takes bigger steps: the far end of a long list is seconds away
int sideStride(int held) => held < 8 ? 1 : (held < 20 ? 3 : 10);

/// The place after moving. One press goes round at the ends; a held button stops there, so it never runs past the end
/// and starts again unseen. From nowhere (-1) ↓ begins at the first channel, ↑ at the last.
int sideStepAt(int at, int by, int size, {required bool held}) {
  if (size == 0) return -1;
  if (at < 0) return by > 0 ? 0 : size - 1;
  final to = at + by;
  if (to >= 0 && to < size) return to;
  if (held) return to < 0 ? 0 : size - 1;
  return to < 0 ? size - 1 : 0;
}

class TvSideList extends StatefulWidget {
  const TvSideList({super.key, required this.tabs, required this.tab, required this.listOf, required this.playingId, required this.isFav, required this.onPick, this.onOpen});

  /// the categories in order ('' = all), and the one the viewer is in (it can be a search that is not in [tabs])
  final List<String> Function() tabs;
  final String Function() tab;
  final List<Channel> Function(String tab) listOf;
  final String playingId;
  final bool Function(Channel c) isFav;
  final void Function(Channel c, String tab) onPick;

  /// shown / put away
  final void Function(bool open)? onOpen;

  /// [tab] while the viewer's channel search is on
  static const search = '__search__';

  /// rows in view; the remote's place stays in the middle
  static const rows = 9;

  /// nobody presses anything for this long: the list goes away by itself
  static const idle = Duration(seconds: 5);

  /// the channel opens once the remote rests on it this long: running past twenty channels opens one, not twenty
  static const rest = Duration(milliseconds: 600);

  /// the order stays put this long while going through it, though the channel check keeps sorting the list
  static const keep = Duration(minutes: 1);

  @override
  State<TvSideList> createState() => TvSideListState();
}

class TvSideListState extends State<TvSideList> {
  bool _open = false;
  String _tab = '';
  List<Channel> _list = const [];

  /// where the remote is; -1 = a category just opened that doesn't have the playing channel
  int _at = -1;
  int _held = 0;
  DateTime _used = DateTime(0);
  Timer? _idleT, _restT;

  bool get isOpen => _open;

  @override
  void dispose() {
    _idleT?.cancel();
    _restT?.cancel();
    super.dispose();
  }

  String get _playingKey {
    final id = widget.playingId;
    final c = _list.where((c) => c.id == id).firstOrNull ?? Engine.channels.value.where((c) => c.id == id).firstOrNull;
    return c == null ? '' : liveKey(c);
  }

  /// copies of one channel count once; the copy on screen stands for its channel
  List<Channel> _once(List<Channel> all) {
    final at = <String, int>{};
    final out = <Channel>[];
    for (final c in all) {
      final k = liveKey(c);
      final had = at[k];
      if (had == null) {
        at[k] = out.length;
        out.add(c);
      } else if (c.id == widget.playingId) {
        out[had] = c;
      }
    }
    return out;
  }

  int _find(List<Channel> l) {
    final k = _playingKey;
    return k.isEmpty ? -1 : l.indexWhere((c) => liveKey(c) == k);
  }

  void _show() {
    if (_open) return;
    var tab = widget.tab();
    var list = _once(widget.listOf(tab));
    if (list.isEmpty) list = _once(widget.listOf(tab = '')); // no favourites yet, or a search that found nothing
    final fresh = _find(list);
    if (tab == _tab && _find(_list) >= 0) {
      final same = DateTime.now().difference(_used) < TvSideList.keep && _list.length == list.length;
      // (a channel that turned out to be off air left the list: go on from its old place)
      if (same || fresh < 0) list = _list;
    }
    _tab = tab;
    _list = list;
    _at = _find(list);
    _open = true;
    widget.onOpen?.call(true);
  }

  void _wake() {
    _used = DateTime.now();
    _idleT?.cancel();
    _idleT = Timer(TvSideList.idle, close);
  }

  void close() {
    _idleT?.cancel();
    _restT?.cancel();
    if (!_open || !mounted) return;
    setState(() => _open = false);
    widget.onOpen?.call(false);
  }

  /// ↑ ↓: to the channel above (-1) or below (1); [repeat] = the button is held
  void move(int by, {bool repeat = false}) {
    _held = repeat ? _held + 1 : 0;
    setState(() {
      _show();
      _at = sideStepAt(_at, by * sideStride(_held), _list.length, held: repeat);
    });
    _wake();
    _restT?.cancel();
    _restT = Timer(TvSideList.rest, _pick);
  }

  /// ← →: the first press only shows the list, then the category before / after
  void tab(int by) {
    _restT?.cancel();
    _wake();
    if (!_open) return setState(_show);
    final tabs = widget.tabs();
    var i = tabs.indexOf(_tab);
    if (i < 0 && by < 0) i = 0;
    for (var n = 1; n <= tabs.length; n++) {
      final to = tabs[(i + n * by) % tabs.length];
      final list = _once(widget.listOf(to));
      if (list.isEmpty) continue;
      return setState(() {
        _tab = to;
        _list = list;
        _at = _find(list);
      });
    }
  }

  /// OK: opens the chosen channel at once, or puts the list away when it already plays
  void ok() {
    if (!_open || _list.isEmpty) return close();
    if (_at < 0) setState(() => _at = 0);
    if (_at == _find(_list)) return close();
    _wake();
    _pick();
  }

  void _pick() {
    _restT?.cancel();
    if (!mounted || _at < 0 || _at >= _list.length || _at == _find(_list)) return;
    widget.onPick(_list[_at], _tab);
  }

  @override
  Widget build(BuildContext context) {
    if (!_open) return const SizedBox.shrink();
    final from = (_at - TvSideList.rows ~/ 2).clamp(0, (_list.length - TvSideList.rows).clamp(0, _list.length));
    final playing = _find(_list);
    final generic = genericLogos(Engine.channels.value);
    final (en, bn) = switch (_tab) {
      '' => ('All', 'সব'),
      '__fav__' => ('Favourites', 'পছন্দের'),
      TvSideList.search => ('Search', 'খোঁজা'),
      _ => liveCatNames(_tab),
    };
    String n(int v) => t('$v', bnNum(v));
    const arrow = TextStyle(fontSize: 24, height: 1, color: Colors.white60);
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        width: 300,
        height: double.infinity,
        color: Colors.black.withValues(alpha: 0.8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Column(children: [
          Row(children: [
            const Text('‹', style: arrow),
            Expanded(child: Text(t(en, bn), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white))),
            const Text('›', style: arrow),
          ]),
          Text(_at < 0 ? n(_list.length) : '${n(_at + 1)} / ${n(_list.length)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white60)),
          const SizedBox(height: 8),
          Expanded(
            child: Column(children: [
              for (var i = from; i < from + TvSideList.rows; i++)
                Expanded(child: i < _list.length ? _row(_list[i], here: i == _at, playing: i == playing, generic: generic) : const SizedBox.shrink()),
            ]),
          ),
          const SizedBox(height: 8),
          Text(t('↑ ↓ channel (hold to run) · ← → category', '↑ ↓ চ্যানেল (চেপে ধরলে দ্রুত) · ← → ধরন'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
        ]),
      ),
    );
  }

  Widget _row(Channel c, {required bool here, required bool playing, required Set<String> generic}) {
    final own = realLogo(c, generic);
    final name = Text(tileName(c.name), maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black87, fontSize: 9.5, fontWeight: FontWeight.w800, height: 1.1));
    return Container(
      key: here ? const ValueKey('side-here') : null,
      decoration: BoxDecoration(color: here ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(children: [
        Container(
          width: 58,
          height: 36,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(7), border: here ? Border.all(color: Colors.black26) : null),
          child: own == null ? name : CachedNetworkImage(imageUrl: own, fit: BoxFit.contain, errorWidget: (_, __, ___) => name),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: here ? Colors.black : Colors.white))),
        if (widget.isFav(c)) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.favorite_rounded, size: 14, color: Color(0xFFF43F5E))),
        if (playing)
          Container(
            margin: const EdgeInsets.only(left: 6),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(4)),
            child: const Text('LIVE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white)),
          ),
      ]),
    );
  }
}
