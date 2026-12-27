/// What the viewer sees of the sleep timer: the menu ([pickSleep]), the time on the button ([sleepShort])
/// and the countdown card of the last minute ([SleepCard]). The time itself is kept in engine/sleep_timer.dart.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/sleep_timer.dart';
import 'app.dart';

/// 28 → "২৮" in Bangla
String _num(int v) => t('$v', '$v'.replaceAllMapped(RegExp(r'\d'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]));

/// the time left for the button, "28 min"; null while the timer is off
String? sleepShort() => SleepTimer.on ? '${_num((SleepTimer.left.inSeconds / 60).ceil())} ${t('min', 'মিনিট')}' : null;

/// the menu: Off · 30 · 60 · 90 minutes
Future<void> pickSleep(BuildContext context) async {
  final pick = await showModalBottomSheet<int>(
    context: context,
    backgroundColor: const Color(0xF0141418),
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(t('Stops by itself after', 'এই সময় পর নিজে বন্ধ হবে'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
        for (final m in [0, ...SleepTimer.choices])
          ListTile(
            autofocus: m == SleepTimer.minutes, // the remote starts on the current choice
            title: Text(m == 0 ? t('Off', 'বন্ধ') : '${_num(m)} ${t('minutes', 'মিনিট')}'),
            trailing: m == SleepTimer.minutes ? const Icon(Icons.check, color: brand) : null,
            onTap: () => Navigator.pop(ctx, m),
          ),
      ]),
    ),
  );
  if (pick != null) SleepTimer.set(pick);
}

/// Rebuilds [builder] when the timer changes, and every 5 seconds while it runs (so the minutes on a button are right).
class SleepBuilder extends StatefulWidget {
  const SleepBuilder({super.key, required this.builder});
  final WidgetBuilder builder;
  @override
  State<SleepBuilder> createState() => _SleepBuilderState();
}

class _SleepBuilderState extends State<SleepBuilder> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    SleepTimer.changed.addListener(_changed);
    _setTick();
  }

  @override
  void dispose() {
    SleepTimer.changed.removeListener(_changed);
    _tick?.cancel();
    super.dispose();
  }

  void _setTick() {
    _tick?.cancel();
    _tick = SleepTimer.on ? Timer.periodic(const Duration(seconds: 5), (_) => setState(() {})) : null;
  }

  void _changed() {
    _setTick();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// The last minute: "Stops in 42 s · Keep playing", over everything (main.dart puts it there).
/// The remote's OK keeps playing and Back puts the card away; all other keys still go to the player.
class SleepCard extends StatefulWidget {
  const SleepCard({super.key});
  @override
  State<SleepCard> createState() => _SleepCardState();
}

class _SleepCardState extends State<SleepCard> {
  Timer? _tick;
  bool _away = false; // Back put the card away, until the timer is set again

  @override
  void initState() {
    super.initState();
    SleepTimer.changed.addListener(_changed);
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
    _wait();
  }

  @override
  void dispose() {
    SleepTimer.changed.removeListener(_changed);
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    _tick?.cancel();
    super.dispose();
  }

  void _changed() {
    _away = false;
    _wait();
    if (mounted) setState(() {});
  }

  /// sleeps until the last minute, then counts every second
  void _wait() {
    _tick?.cancel();
    if (!SleepTimer.on) return;
    final early = SleepTimer.left - SleepTimer.warn;
    _tick = Timer(early > Duration.zero ? early : const Duration(seconds: 1), () {
      if (mounted) setState(() {});
      _wait();
    });
  }

  bool get _shown => SleepTimer.on && !_away && SleepTimer.left <= SleepTimer.warn && SleepTimer.somethingPlays;

  KeyEventResult _onKey(KeyEvent e) {
    if (!_shown) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final ok = AppState.tv && (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter);
    final back = k == LogicalKeyboardKey.goBack || k == LogicalKeyboardKey.escape;
    if (!ok && !back) return KeyEventResult.ignored;
    // a menu or box is open over the player: the key is meant for it
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null && ModalRoute.of(focused) is PopupRoute) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      if (ok) {
        SleepTimer.set(SleepTimer.more);
      } else {
        setState(() => _away = true);
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    // (a picture-in-picture window is too small for it)
    if (!_shown || MediaQuery.sizeOf(context).width < 320) return const SizedBox.shrink();
    final s = (SleepTimer.left.inMilliseconds / 1000).ceil();
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 56, 16, 0),
          child: Material(
            color: const Color(0xF216161F),
            elevation: 12,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.bedtime_rounded, color: amber, size: 22),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    t('Stops in $s s', '${_num(s)} সেকেন্ড পর বন্ধ হবে'),
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ),
                const SizedBox(width: 14),
                // the remote uses _onKey, so its place on the page stays
                ExcludeFocus(child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                  onPressed: () => SleepTimer.set(SleepTimer.more),
                  child: Text('${t('Keep playing', 'চালু রাখুন')}${AppState.tv ? ' (OK)' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                )),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
