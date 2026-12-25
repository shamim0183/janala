/// A Live TV category button (same look as Normal Janala): a small picture, the name, and the exact number of
/// channels in a round badge on the corner, like the unread count in Messenger.
library;

import 'package:flutter/material.dart';

import '../../../../ui/app.dart';
import '../../../../ui/widgets.dart';
import '../../domain/live_cats.dart';

const _icons = <String, IconData>{
  '': Icons.live_tv_rounded,
  '__fav__': Icons.favorite_rounded,
  'Bangla News': Icons.newspaper_rounded,
  'Sports': Icons.emoji_events_rounded,
  'Kids': Icons.child_care_rounded,
  'Bangla Movies': Icons.movie_rounded,
  'Hindi Movies': Icons.movie_rounded,
  'English Movies': Icons.movie_rounded,
  'Hindi / India': Icons.theaters_rounded,
  'Music': Icons.music_note_rounded,
  'Islamic': Icons.nightlight_round,
  'Religious': Icons.auto_awesome_rounded,
  'News': Icons.public_rounded,
  'Documentary': Icons.explore_rounded,
  'English': Icons.translate_rounded,
  'Entertainment': Icons.celebration_rounded,
};

/// [id]: '' = all channels, '__fav__' = favourites, else a category from [liveCats]
class LiveCatChip extends StatelessWidget {
  const LiveCatChip({super.key, required this.id, required this.count, required this.on, required this.onTap, this.glass = false, this.light = false, this.small = false});
  final String id;
  final int count;
  final bool on;

  /// over the video
  final bool glass;

  /// the chosen one is white (Live TV page) instead of red (player)
  final bool light;

  /// phone held sideways: less of the picture covered
  final bool small;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fav = id == '__fav__';
    final (en, bn) = id.isEmpty ? ('All', 'সব') : fav ? ('Favourites', 'পছন্দের') : liveCatNames(id);
    final fill = !on
        ? (glass ? Colors.black.withValues(alpha: 0.45) : ink700)
        : fav
            ? const Color(0xFFE11D48)
            : light
                ? Colors.white
                : brand;
    final fg = on && light && !fav ? Colors.black : Colors.white;
    final n = '$count';
    final numStyle = TextStyle(fontSize: small ? 9 : 10.5, height: 1.1, fontWeight: FontWeight.w800, color: Colors.white);
    // a long number gets its own room, so the badge (it sticks out 10) never covers the name
    final num = TextPainter(
      text: TextSpan(text: t(n, bnNum(count)), style: DefaultTextStyle.of(context).style.merge(numStyle)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final room = count > 0 ? num.width + 13 - 10 + 1 : 0.0;
    num.dispose();
    return Stack(clipBehavior: Clip.none, children: [
      Material(
        color: fill,
        shape: StadiumBorder(side: BorderSide(color: on ? Colors.white : Colors.white.withValues(alpha: glass ? 0.25 : 0.08))),
        child: Pressable(
          radius: 22,
          ringInside: true,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.only(left: small ? 10 : 14, right: room > (small ? 10 : 14) ? room : (small ? 10 : 14)),
            child: Center(
              widthFactor: 1,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _icon(fg, fav),
                SizedBox(width: small ? 5 : 7),
                Text(t(en, bn), style: TextStyle(fontSize: small ? 11.5 : 13.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: fg)),
              ]),
            ),
          ),
        ),
      ),
      if (count > 0)
        Positioned(
          top: -7,
          right: -10,
          child: IgnorePointer(
            child: Container(
              constraints: BoxConstraints(minWidth: small ? 16 : 20),
              height: small ? 16 : 20,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fav ? const Color(0xFFE11D48) : const Color(0xFF16A34A),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: bg, width: 1.5),
              ),
              child: Text(t(n, bnNum(count)), style: numStyle),
            ),
          ),
        ),
    ]);
  }

  Widget _icon(Color fg, bool fav) {
    if (id == 'Bangladesh') {
      return Container(
        width: 19,
        height: 13,
        alignment: const Alignment(-0.15, 0),
        decoration: BoxDecoration(color: const Color(0xFF006A4E), borderRadius: BorderRadius.circular(3)),
        child: Container(width: 7.5, height: 7.5, decoration: const BoxDecoration(color: Color(0xFFF42A41), shape: BoxShape.circle)),
      );
    }
    if (id == 'India Bangla') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          width: 19,
          height: 13,
          child: Stack(alignment: Alignment.center, children: [
            const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: ColoredBox(color: Color(0xFFFF9933))),
              Expanded(child: ColoredBox(color: Colors.white)),
              Expanded(child: ColoredBox(color: Color(0xFF138808))),
            ]),
            Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF000080), width: 0.8))),
          ]),
        ),
      );
    }
    return Icon(_icons[id] ?? Icons.grid_view_rounded, size: small ? 13 : 16, color: fav && !on ? const Color(0xFFF43F5E) : fg.withValues(alpha: 0.85));
  }
}
