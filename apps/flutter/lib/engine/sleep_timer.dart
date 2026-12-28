/// স্লিপ টাইমার: বাছা মিনিট পরে ভিডিও নিজে বন্ধ হয়। মিনিট বদলাতে [SleepTimer.choices]।
///
/// Sleep timer: films and live TV stop by themselves after a while (same as Normal Janala's sleepTimer.ts).
///
/// How it works:
///  1. The viewer picks 30, 60 or 90 minutes in the player → [SleepTimer.set].
///  2. Every player tells the timer it exists → [SleepTimer.add], and [SleepTimer.remove] when it closes.
///  3. In the last minute SleepCard (ui/sleep_ui.dart) shows a countdown with "Keep playing".
///  4. When the time is up, every player's own `stop` runs, and the app stays quiet until somebody touches it.
///
/// There is one timer for the whole app, so it goes on through the next episode and other channels.
/// It is not saved: a new start of the app has no timer.
///
/// To offer other times, change [choices] here (and SLEEP_CHOICES / SleepTimer.java in Normal Janala).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

class SleepTimer {
  SleepTimer._();

  static const choices = [30, 60, 90];

  /// minutes added by "Keep playing"
  static const more = 30;

  /// the countdown card shows this long before the end
  static const warn = Duration(minutes: 1);

  /// goes up on every change; the button and the card listen to it
  static final changed = ValueNotifier<int>(0);

  /// the choice that is ticked, 0 = off
  static int minutes = 0;

  /// the timer stopped something and nobody has touched the app since: no music, no channel by itself
  static bool asleep = false;

  /// tests put their own clock here
  @visibleForTesting
  static Duration Function() clock = () => _watch.elapsed;
  static final _watch = Stopwatch()..start(); // only goes forward, also when a TV corrects its clock

  static Duration _endsAt = Duration.zero;
  static Timer? _timer;
  static final _players = <Object, ({bool Function() plays, VoidCallback stop})>{};

  static bool get on => minutes > 0;
  static Duration get left {
    final d = _endsAt - clock();
    return on && d > Duration.zero ? d : Duration.zero;
  }

  /// is a film or channel on screen right now?
  static bool get somethingPlays => _players.values.any((p) => p.plays());

  static void add(Object who, {required bool Function() plays, required VoidCallback stop}) => _players[who] = (plays: plays, stop: stop);
  static void remove(Object who) => _players.remove(who);

  /// 0 = off
  static void set(int min) {
    minutes = min;
    _endsAt = clock() + Duration(minutes: min);
    _timer?.cancel();
    if (on) _timer = Timer(left, _end);
    changed.value++;
  }

  static void _end() {
    if (left > const Duration(milliseconds: 500)) {
      _timer = Timer(left, _end); // the timer came early
      return;
    }
    final any = somethingPlays;
    final stops = [for (final p in _players.values) p.stop];
    if (any) asleep = true; // before the players close: the music must not start then
    set(0);
    if (!any) return;
    for (final stop in stops) {
      stop();
    }
  }

  /// somebody touched the app or pressed a key
  static void wake() => asleep = false;
}
