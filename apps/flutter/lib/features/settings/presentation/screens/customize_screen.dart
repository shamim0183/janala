/// "Customize Home & Live TV": switch Home rows, sports and Live TV categories on / off, and drag Home rows
/// into the order you like.
///  • PC / phone: drag the ⠿ handle (phone: or long-press the row) and drop it where you want.
///  • TV remote: focus ⠿, press OK to pick the row up, ↑ ↓ moves it live, OK (or Back) puts it down.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/catalog.dart' show rowDefs;
import '../../../../engine/engine.dart';
import '../../../../ui/app.dart';
import '../../../../ui/view_prefs.dart';
import '../../../live_tv/domain/live_cats.dart' show liveCatNames, liveCatRank, liveInfo;

/// every Home section the user can switch (id, English, Bangla)
List<(String, String, String)> homeSections() => [
      ('hero', 'Big banner at the top', 'উপরের বড় ব্যানার'),
      ('live-matches', 'Live football & cricket', 'লাইভ ফুটবল ও ক্রিকেট'),
      ('my-videos', 'My videos (files on this device)', 'আমার ভিডিও (এই ডিভাইসের ফাইল)'),
      ('continue', 'Continue watching', 'আবার দেখুন'),
      ('new-episodes', 'New episodes of your favourites', 'পছন্দের সিরিজের নতুন পর্ব'),
      ('later', 'Watch later', 'পরে দেখব'),
      ('fav', 'Favourites', 'পছন্দের'),
      ('trending', 'Trending now', 'এখন ট্রেন্ডিং'),
      ('new-movies', 'New movies (all languages)', 'নতুন মুভি (সব ভাষা)'),
      ('new-series', 'New TV & web series (all languages)', 'নতুন সিরিজ (সব ভাষা)'),
      for (final (id, en, bn, _) in rowDefs) (id, en, bn),
      ('top', 'Top rated', 'সেরা রেটিং'),
    ];

/// Home sections that stay at the very top (banner, live matches): they can be hidden, not moved.
const _pinnedTop = {'hero', 'live-matches', 'my-videos'};

/// ids of the Home rows the user can move, in Janala's default order
/// Shown under a Home row that is switched on but empty, so it doesn't look broken.
String emptyReason(String id) => switch (id) {
      'continue' => t('Empty for now · shows once you start watching something', 'এখন খালি · কিছু দেখা শুরু করলে এখানে আসবে'),
      'new-episodes' => t('Empty for now · shows when a series you marked ♥ gets a new episode', 'এখন খালি · ♥ দেওয়া সিরিজে নতুন পর্ব এলে এখানে আসবে'),
      'later' => t('Empty for now · tap 🔖 Watch later on a movie or series', 'এখন খালি · কোনো মুভি বা সিরিজে 🔖 "পরে দেখব" চাপুন'),
      'fav' => t('Empty for now · tap ♥ on a movie or series you love', 'এখন খালি · পছন্দের মুভি বা সিরিজে ♥ চাপুন'),
      'trending' => t('Empty for now · today’s trending titles aren’t on your servers yet', 'এখন খালি · আজকের ট্রেন্ডিং টাইটেলগুলো এখনো আপনার সার্ভারে আসেনি'),
      _ => t('Empty for now · nothing like this on your servers yet', 'এখন খালি · আপনার সার্ভারে এমন কিছু এখনো নেই'),
    };

List<String> homeRowIds() => [for (final (id, _, _) in homeSections()) if (!_pinnedTop.contains(id)) id];

class CustomizePage extends StatefulWidget {
  const CustomizePage({super.key});
  @override
  State<CustomizePage> createState() => _CustomizePageState();
}

class _CustomizePageState extends State<CustomizePage> {
  /// TV remote: the row picked up with OK (moves with ↑ ↓ until OK / Back)
  String? _moving;
  final _handles = <String, FocusNode>{};

  FocusNode _handle(String id) => _handles.putIfAbsent(id, () => FocusNode(debugLabel: 'move-$id'));

  @override
  void dispose() {
    for (final f in _handles.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _reorder(List<String> rows, int from, int to) {
    if (to > from) to -= 1; // ReorderableList counts the gap the row leaves
    if (from == to) return;
    final next = List.of(rows)..removeAt(from);
    next.insert(to, rows[from]);
    ViewPrefs.setHomeOrder(next);
  }

  /// remote / keyboard on the ⠿ handle
  KeyEventResult _onHandleKey(List<String> rows, String id, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final ok = k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.gameButtonA;
    if (e is KeyDownEvent && ok) {
      setState(() => _moving = _moving == id ? null : id);
      return KeyEventResult.handled;
    }
    if (_moving != id) return KeyEventResult.ignored;
    if (e is KeyDownEvent && (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.goBack)) {
      setState(() => _moving = null);
      return KeyEventResult.handled;
    }
    final d = k == LogicalKeyboardKey.arrowUp ? -1 : (k == LogicalKeyboardKey.arrowDown ? 1 : 0);
    if (d == 0) return KeyEventResult.handled; // ← → do nothing while a row is picked up
    ViewPrefs.moveHome(rows, id, d); // KeyRepeat too: hold ↓ to travel far
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _handles[id]?.context;
      if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, alignment: 0.5, duration: const Duration(milliseconds: 120));
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, ViewPrefs.homeHidden, ViewPrefs.homeOrder, ViewPrefs.homeFilled, ViewPrefs.liveHidden, Engine.liveShowAll, Engine.channels]),
      builder: (context, _) {
        final sections = homeSections();
        final names = {for (final (id, en, bn) in sections) id: (en, bn)};
        final rows = ViewPrefs.orderedIds(homeRowIds()); // as Home shows them now
        final moved = ViewPrefs.homeOrder.value.isNotEmpty;
        final touch = !AppState.tv;
        final cats = <String>{
          for (final c in Engine.channels.value) ...liveInfo(c).cats,
          ...ViewPrefs.liveHidden.value, // keep hidden ones listed even when no channel is left
        }.toList()
          ..sort((a, b) => liveCatRank(a) - liveCatRank(b));
        // Back while a row is picked up (TV remote): put the row down, stay on this page
        return PopScope(
          canPop: _moving == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _moving != null) setState(() => _moving = null);
          },
          child: Scaffold(
          backgroundColor: bg,
          appBar: AppBar(backgroundColor: bg, title: Text(t('Customize Home & Live TV', 'হোম ও লাইভ টিভি সাজান'))),
          body: CustomScrollView(slivers: [
            SliverList.list(children: [
              _Head(
                t('Home rows', 'হোম-এর সারি'),
                AppState.tv
                    ? t('Switch off what you never watch. To move a row: go to ⠿, press OK, move it with ↑ ↓, press OK again.',
                        'যা দেখেন না তা বন্ধ করুন। সারি সরাতে: ⠿ এ যান, OK চাপুন, ↑ ↓ দিয়ে সরান, আবার OK চাপুন।')
                    : t('Switch off what you never watch, and drag ⠿ to put your favourite rows first (e.g. Korean at the top).',
                        'যা দেখেন না তা বন্ধ করুন, আর ⠿ ধরে টেনে পছন্দের সারি উপরে আনুন (যেমন কোরিয়ান সবার আগে)।'),
              ),
              _Actions(
                onAll: () => ViewPrefs.setHomeAll(sections.map((x) => x.$1), true),
                onNone: () => ViewPrefs.setHomeAll(sections.map((x) => x.$1), false),
                onReset: moved ? ViewPrefs.resetHomeOrder : null,
              ),
              for (final (id, en, bn) in sections)
                if (_pinnedTop.contains(id))
                  _Switch(label: t(en, bn), value: ViewPrefs.showsHome(id), onChanged: (v) => ViewPrefs.setHome(id, v), sub: t('Always at the top', 'সবসময় সবার উপরে')),
            ]),
            SliverReorderableList(
              itemCount: rows.length,
              onReorder: (a, b) => _reorder(rows, a, b),
              proxyDecorator: (child, _, anim) => AnimatedBuilder(
                animation: anim,
                builder: (_, c) => Material(
                  color: ink800,
                  elevation: 10 * anim.value,
                  shadowColor: Colors.black,
                  borderRadius: BorderRadius.circular(14),
                  child: c,
                ),
                child: child,
              ),
              itemBuilder: (context, i) {
                final id = rows[i];
                final tile = _HomeRowTile(
                  label: t(names[id]!.$1, names[id]!.$2),
                  value: ViewPrefs.showsHome(id),
                  onChanged: (v) => ViewPrefs.setHome(id, v),
                  // my-videos is its own card, not a shelf: never "empty"
                  empty: id == 'my-videos' || ViewPrefs.homeFilled.value == null || ViewPrefs.homeFilled.value!.contains(id) ? null : emptyReason(id),
                  moving: _moving == id,
                  handle: Focus(
                    focusNode: _handle(id),
                    onFocusChange: (f) {
                      if (!f && _moving == id) setState(() => _moving = null);
                    },
                    onKeyEvent: (_, e) => _onHandleKey(rows, id, e),
                    child: ReorderableDragStartListener(index: i, enabled: touch, child: _GripIcon(node: _handle(id), active: _moving == id)),
                  ),
                );
                // phone: a long-press anywhere on the row picks it up too
                return touch
                    ? ReorderableDelayedDragStartListener(key: ValueKey('home-$id'), index: i, child: tile)
                    : KeyedSubtree(key: ValueKey('home-$id'), child: tile);
              },
            ),
            SliverList.list(children: [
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
              if (isAndroidApp && !AppState.tv)
                _Switch(
                  label: t('Always open channels in full screen', 'চ্যানেল সবসময় ফুল স্ক্রিনে খোলো'),
                  sub: t('Off: a channel plays small at the top first, with the list below.', 'বন্ধ: চ্যানেল আগে উপরে ছোট করে চলে, নিচে তালিকা থাকে।'),
                  value: Engine.liveFullFirst,
                  onChanged: (v) => setState(() => Engine.setLiveFullFirst(v)),
                ),
              const SizedBox(height: 32),
            ]),
          ]),
          ),
        );
      },
    );
  }

  static String _catName(String c) {
    final (en, bn) = liveCatNames(c);
    return t(en, bn);
  }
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
  const _Switch({required this.label, required this.value, required this.onChanged, this.sub});
  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: SwitchListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          hoverColor: Colors.white.withValues(alpha: 0.06),
          title: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: value ? null : Colors.white54)),
          subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
          value: value,
          activeThumbColor: bdGreen,
          onChanged: onChanged,
        ),
      );
}

/// A Home row in Customize: ⠿ handle on the left, name, on/off switch on the right.
/// While picked up with the remote it glows amber and says how to put it down.
class _HomeRowTile extends StatelessWidget {
  const _HomeRowTile({required this.label, required this.value, required this.onChanged, required this.handle, required this.moving, this.empty});
  final String label;
  /// why this row isn't on Home even though it is on (nothing in it yet); null = it has titles
  final String? empty;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget handle;
  final bool moving;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: moving ? amber.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: moving ? amber : Colors.transparent, width: 2),
          ),
          child: Row(children: [
            handle,
            Expanded(
              child: SwitchListTile(
                contentPadding: const EdgeInsets.only(left: 4, right: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                hoverColor: Colors.white.withValues(alpha: 0.06),
                title: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: value ? null : Colors.white54)),
                subtitle: moving
                    ? Text(t('↑ ↓ to move · OK to drop', '↑ ↓ দিয়ে সরান · OK চাপলে বসবে'), style: const TextStyle(color: amber, fontSize: 12.5, fontWeight: FontWeight.w600))
                    : !value
                        ? Text(t('Hidden on Home', 'হোম-এ লুকানো'), style: const TextStyle(color: Colors.white38, fontSize: 12))
                        : (empty == null ? null : Text(empty!, style: const TextStyle(color: amber, fontSize: 12))),
                value: value,
                activeThumbColor: bdGreen,
                onChanged: onChanged,
              ),
            ),
          ]),
        ),
      );
}

/// the ⠿ drag handle: grab cursor on PC, a focus ring for the TV remote
class _GripIcon extends StatefulWidget {
  const _GripIcon({required this.node, required this.active});
  final FocusNode node;
  final bool active;
  @override
  State<_GripIcon> createState() => _GripIconState();
}

class _GripIconState extends State<_GripIcon> {
  @override
  void initState() {
    super.initState();
    widget.node.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant _GripIcon old) {
    super.didUpdateWidget(old);
    if (old.node != widget.node) {
      old.node.removeListener(_changed);
      widget.node.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.node.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final focused = widget.node.hasFocus;
    return MouseRegion(
      cursor: widget.active ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
      child: Tooltip(
        message: AppState.tv ? t('OK to move this row', 'সারি সরাতে OK চাপুন') : t('Drag to move', 'টেনে সরান'),
        waitDuration: const Duration(milliseconds: 600),
        child: GestureDetector(
          // mouse / touch: a tap focuses it (keyboard users can then use OK + ↑ ↓ too)
          onTap: widget.node.requestFocus,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 44,
            height: 48,
            margin: const EdgeInsets.only(left: 2),
            decoration: BoxDecoration(
              color: widget.active ? amber : (focused ? Colors.white.withValues(alpha: 0.18) : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
              border: focused && !widget.active ? Border.all(color: Colors.white, width: 2) : null,
            ),
            alignment: Alignment.center,
            child: Icon(Icons.drag_indicator_rounded, size: 24, color: widget.active ? Colors.black : Colors.white60),
          ),
        ),
      ),
    );
  }
}
