/// "Customize Home & Live TV": switch Home rows, sports and Live TV categories on / off.
/// Big switch rows, so it works with a TV remote (↑ ↓ + OK) as well as touch and mouse.
library;

import 'package:flutter/material.dart';

import '../../../../core/catalog.dart' show rowDefs;
import '../../../../engine/engine.dart';
import '../../../../ui/app.dart';
import '../../../../ui/view_prefs.dart';
import '../../../live_tv/domain/isp_channel_probe.dart' show cleanLiveCategory;

/// every Home section the user can switch (id, English, Bangla)
List<(String, String, String)> homeSections() => [
      ('hero', 'Big banner at the top', 'উপরের বড় ব্যানার'),
      ('live-matches', 'Live football & cricket', 'লাইভ ফুটবল ও ক্রিকেট'),
      ('continue', 'Continue watching', 'আবার দেখুন'),
      ('later', 'Watch later', 'পরে দেখব'),
      ('fav', 'Favourites', 'পছন্দের'),
      ('trending', 'Trending now', 'এখন ট্রেন্ডিং'),
      ('new-movies', 'New movies (all languages)', 'নতুন মুভি (সব ভাষা)'),
      ('new-series', 'New TV & web series (all languages)', 'নতুন সিরিজ (সব ভাষা)'),
      for (final (id, en, bn, _) in rowDefs) (id, en, bn),
      ('top', 'Top rated', 'সেরা রেটিং'),
    ];

/// Home sections that stay at the very top (banner, live matches): they can be hidden, not moved.
const _pinnedTop = {'hero', 'live-matches'};

/// ids of the Home rows the user can move, in Janala's default order
List<String> homeRowIds() => [for (final (id, _, _) in homeSections()) if (!_pinnedTop.contains(id)) id];

class CustomizePage extends StatelessWidget {
  const CustomizePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, ViewPrefs.homeHidden, ViewPrefs.homeOrder, ViewPrefs.liveHidden, Engine.liveShowAll, Engine.channels]),
      builder: (context, _) {
        final sections = homeSections();
        final names = {for (final (id, en, bn) in sections) id: (en, bn)};
        final rows = ViewPrefs.orderedIds(homeRowIds()); // as Home shows them now
        final moved = ViewPrefs.homeOrder.value.isNotEmpty;
        final cats = <String>{
          for (final c in Engine.channels.value) cleanLiveCategory(c.category),
          ...ViewPrefs.liveHidden.value, // keep hidden ones listed even when no channel is left
        }.toList()
          ..sort();
        return Scaffold(
          backgroundColor: bg,
          appBar: AppBar(backgroundColor: bg, title: Text(t('Customize Home & Live TV', 'হোম ও লাইভ টিভি সাজান'))),
          body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            _Head(
              t('Home rows', 'হোম-এর সারি'),
              t('Switch off what you never watch, and use ↑ ↓ to put your favourite rows first (e.g. Korean at the top).',
                  'যা দেখেন না তা বন্ধ করুন, আর ↑ ↓ দিয়ে পছন্দের সারি উপরে আনুন (যেমন কোরিয়ান সবার আগে)।'),
            ),
            _Actions(
              onAll: () => ViewPrefs.setHomeAll(sections.map((x) => x.$1), true),
              onNone: () => ViewPrefs.setHomeAll(sections.map((x) => x.$1), false),
              onReset: moved ? ViewPrefs.resetHomeOrder : null,
            ),
            for (final (id, en, bn) in sections)
              if (_pinnedTop.contains(id))
                _Switch(label: t(en, bn), value: ViewPrefs.showsHome(id), onChanged: (v) => ViewPrefs.setHome(id, v)),
            for (var i = 0; i < rows.length; i++)
              _Switch(
                key: ValueKey('home-${rows[i]}'),
                label: t(names[rows[i]]!.$1, names[rows[i]]!.$2),
                value: ViewPrefs.showsHome(rows[i]),
                onChanged: (v) => ViewPrefs.setHome(rows[i], v),
                onUp: i == 0 ? null : () => ViewPrefs.moveHome(rows, rows[i], -1),
                onDown: i == rows.length - 1 ? null : () => ViewPrefs.moveHome(rows, rows[i], 1),
              ),
            _Head(
              t('Live TV categories', 'লাইভ টিভির ক্যাটাগরি'),
              t('Hidden categories disappear from Live TV and the channel bar in the player.', 'বন্ধ করা ক্যাটাগরি লাইভ টিভি আর প্লেয়ারের চ্যানেল-বার থেকে সরে যাবে।'),
            ),
            if (cats.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(t('Live TV channels are still loading…', 'লাইভ টিভি চ্যানেল এখনো লোড হচ্ছে…'), style: const TextStyle(color: Colors.white54)),
              )
            else ...[
              _Actions(onAll: () => ViewPrefs.setLiveAll(cats, true), onNone: () => ViewPrefs.setLiveAll(cats, false)),
              for (final c in cats)
                _Switch(label: _catName(c), value: ViewPrefs.showsLiveCat(c), onChanged: (v) => ViewPrefs.setLiveCat(c, v)),
            ],
            _Head(t('Live TV channels', 'লাইভ টিভি চ্যানেল'), null),
            _Switch(
              label: t('Also show channels that don’t play on my internet', 'আমার ইন্টারনেটে চলে না এমন চ্যানেলও দেখাও'),
              sub: t('Off (recommended): Janala checks every channel on your ISP and shows only the ones that play.', 'বন্ধ (ভালো): জানালা আপনার ISP-তে প্রতিটা চ্যানেল যাচাই করে, শুধু যেগুলো চলে সেগুলোই দেখায়।'),
              value: Engine.liveShowAll.value,
              onChanged: Engine.setLiveShowAll,
            ),
          ]),
        );
      },
    );
  }

  static String _catName(String c) => switch (c) {
        'Sports' => t('Sports', 'স্পোর্টস'),
        'Bangla' => t('Bangla', 'বাংলা'),
        'News' => t('News', 'খবর'),
        'Movies' => t('Movies', 'মুভি'),
        'Kids' => t('Kids', 'কিডস'),
        'Hindi / India' => t('Hindi / India', 'হিন্দি / ইন্ডিয়া'),
        'English' => t('English', 'ইংরেজি'),
        'Music' => t('Music', 'গান'),
        'Documentary' => t('Documentary', 'ডকুমেন্টারি'),
        'Islamic' => t('Islamic', 'ইসলামিক'),
        'Entertainment' => t('Entertainment', 'বিনোদন'),
        'Other' => t('Other', 'অন্যান্য'),
        _ => c,
      };
}

class _Head extends StatelessWidget {
  const _Head(this.title, this.sub);
  final String title;
  final String? sub;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 13.5, letterSpacing: 0.4)),
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(sub!, style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
          ],
        ]),
      );
}

class _Actions extends StatelessWidget {
  const _Actions({required this.onAll, required this.onNone, this.onReset});
  final VoidCallback onAll, onNone;
  final VoidCallback? onReset;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
        child: Wrap(spacing: 8, runSpacing: 6, children: [
          OutlinedButton.icon(onPressed: onAll, icon: const Icon(Icons.done_all_rounded, size: 18), label: Text(t('Show all', 'সব দেখাও'))),
          OutlinedButton.icon(onPressed: onNone, icon: const Icon(Icons.visibility_off_outlined, size: 18), label: Text(t('Hide all', 'সব লুকাও'))),
          if (onReset != null)
            OutlinedButton.icon(onPressed: onReset, icon: const Icon(Icons.restart_alt_rounded, size: 18), label: Text(t('Reset order', 'আগের ক্রমে ফেরাও'))),
        ]),
      );
}

class _Switch extends StatelessWidget {
  const _Switch({super.key, required this.label, required this.value, required this.onChanged, this.sub, this.onUp, this.onDown});
  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// set for Home rows: move the row up / down (null = can't move further)
  final VoidCallback? onUp, onDown;
  bool get _movable => onUp != null || onDown != null;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Row(children: [
          Expanded(
            child: SwitchListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              hoverColor: Colors.white.withValues(alpha: 0.06),
              title: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: value ? null : Colors.white54)),
              subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
              value: value,
              activeThumbColor: bdGreen,
              onChanged: onChanged,
            ),
          ),
          if (_movable) ...[
            _Move(icon: Icons.keyboard_arrow_up_rounded, tip: t('Move up', 'উপরে নাও'), onTap: onUp),
            _Move(icon: Icons.keyboard_arrow_down_rounded, tip: t('Move down', 'নিচে নাও'), onTap: onDown),
          ],
        ]),
      );
}

/// ↑ / ↓ button: big enough for touch, focusable for the TV remote (→ from the switch).
class _Move extends StatelessWidget {
  const _Move({required this.icon, required this.tip, required this.onTap});
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tip,
        onPressed: onTap,
        icon: Icon(icon, size: 26),
        color: Colors.white70,
        disabledColor: Colors.white12,
        focusColor: Colors.white.withValues(alpha: 0.18),
        hoverColor: Colors.white.withValues(alpha: 0.10),
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      );
}
