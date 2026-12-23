/// Live TV: when a channel doesn't open or keeps stalling, the same channel from the next server plays by itself.
/// Every copy is tried at most once per pick (no endless hopping). Used by the small and the full-screen player.
library;

import 'dart:async';

import 'package:media_kit/media_kit.dart';

import '../core/types.dart';
import '../features/live_tv/domain/live_cats.dart' show abroadTag;
import 'channel_health.dart';
import 'engine.dart';
import 'problems.dart';

final liveLeadNum = RegExp(r'^\s*\d+[\s.\-_:)\]]+');
final _parenRe = RegExp(r'\([^)]*\)|\[[^\]]*\]');
final _noiseRe = RegExp(r'\b(hd|fhd|uhd|sd|4k|720p|1080p|live|bd|backup|server|tv)\b', caseSensitive: false);
final _keepRe = RegExp(r'[^a-z0-9\u0980-\u09ff]');
final _keys = Expando<String>();

/// Same channel on several servers → same key ("01. T Sports HD" = "T Sports (1080p)"), but "NTV (Turkiye)" is not a copy
/// of the Bangla NTV. Remembered: Live TV asks for thousands of keys on every rebuild.
String liveKey(Channel c) {
  final k = _keys[c] ??= () {
    final cleaned = c.name
        .toLowerCase()
        .replaceFirst(liveLeadNum, '')
        .replaceAll(_parenRe, ' ')
        .replaceAll(_noiseRe, ' ')
        .replaceAll(_keepRe, '');
    final base = cleaned.isNotEmpty ? cleaned : c.name.toLowerCase().replaceAll(_keepRe, '');
    return base.isEmpty ? '' : base + abroadTag(c);
  }();
  return k.isNotEmpty ? k : c.id;
}

/// the channel [by] places after the playing one (round at the ends); copies of one channel count once, null = empty list
Channel? stepChannel(List<Channel> list, String playingId, int by) {
  final seen = <String>{};
  final one = [for (final c in list) if (seen.add(liveKey(c))) c];
  if (one.isEmpty) return null;
  final now = list.where((c) => c.id == playingId).firstOrNull ?? Engine.channels.value.where((c) => c.id == playingId).firstOrNull;
  final i = now == null ? -1 : one.indexWhere((c) => liveKey(c) == liveKey(now));
  return one[i < 0 ? 0 : (i + by) % one.length];
}

/// which copy of a channel to play: 0 = plays here · 1 = plays here but answers slowly · 2 = not checked yet
int liveCopyStep(Channel c) => switch (ChannelHealth.speed(c)) { 3 => 2, 2 => 1, _ => 0 };

/// Decides when a live picture is "bad": it never starts, stops for long, or stops again and again.
/// Times are in ms, given by the caller (so it can be tested without waiting).
class StallGuard {
  static const startMs = 12000; // no picture after opening
  static const startMoreMs = 8000; // …when another server has the same channel
  static const stopMs = 10000; // one long stop
  static const windowMs = 60000; // …or [maxStops] stops within this time
  static const maxStops = 4;

  bool shown = false;
  int _startMs = startMs;
  int? _since;
  final List<int> _stops = [];

  void opened(int now, {bool more = false}) {
    _startMs = more ? startMoreMs : startMs;
    shown = false;
    _since = now;
    _stops.clear();
  }

  void buffering(bool on, int now) {
    if (!on) {
      _since = null;
      return;
    }
    if (_since != null) return;
    _since = now;
    if (shown) _stops.add(now);
  }

  /// the picture moved
  void moved(int now) {
    shown = true;
    _since = null;
  }

  /// paused by the viewer or another tab: that time doesn't count
  void idle(int now) {
    if (_since != null) _since = now;
  }

  bool bad(int now) {
    final s = _since;
    if (s != null && now - s >= (shown ? stopMs : _startMs)) return true;
    _stops.removeWhere((t) => now - t > windowMs);
    return _stops.length >= maxStops;
  }
}

/// The copies of one picked channel, each used once; a single copy gets one more try with a fresh link.
class CopyQueue {
  CopyQueue(this.current, List<Channel> copies) : _left = [for (final c in copies) if (c.url != current.url) c];
  Channel current;
  final List<Channel> _left;
  bool _again = false;
  bool get more => _left.isNotEmpty;

  /// what to play after [current] failed; null = nothing left
  Channel? next({required bool retry}) {
    if (_left.isNotEmpty) return current = _left.removeAt(0);
    if (!retry || _again) return null;
    _again = true;
    return current;
  }
}

/// Watches one player while it shows live TV.
class LiveWatch {
  LiveWatch(this.player, {required this.play, required this.gaveUp}) {
    _subs = [
      player.stream.buffering.listen((v) => _guard.buffering(v, _now)),
      player.stream.position.listen((p) {
        if (p <= Duration.zero || p == _pos) return;
        _pos = p;
        if (_on && _movedAt == 0) Problems.channelResult(true);
        _movedAt = _now;
        _guard.moved(_now);
      }),
      // mpv also reports small, harmless errors here: only when the picture isn't moving 2 s later it counts
      player.stream.error.listen((_) => _suspect()),
      player.stream.completed.listen((v) {
        if (v) _suspect(); // a live channel never ends: the server closed it
      }),
    ];
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_on) return;
      if (!player.state.playing) return _guard.idle(_now);
      if (_guard.bad(_now)) _fail(broken: !_guard.shown);
    });
  }

  final Player player;

  /// open this copy of the channel (a fresh link is asked for there)
  final void Function(Channel c) play;

  /// no copy plays
  final void Function() gaveUp;

  late final List<StreamSubscription> _subs;
  late final Timer _tick;
  Timer? _errT;
  final _guard = StallGuard();
  CopyQueue? _q;
  bool _on = false;
  int _openedAt = 0;
  Duration _pos = Duration.zero;
  int _movedAt = 0;
  static final _clock = Stopwatch()..start();
  int get _now => _clock.elapsedMilliseconds;

  /// the copy on screen (it can differ from the one picked)
  Channel? get current => _q?.current;

  /// the viewer picked a channel
  void picked(Channel c) {
    _q = CopyQueue(c, Engine.liveCopies(c));
    _on = true;
    _opened();
  }

  void stop() {
    _on = false;
    _errT?.cancel();
    _errT = null;
  }

  void _opened() {
    _errT?.cancel();
    _errT = null;
    _pos = Duration.zero;
    _movedAt = 0;
    _openedAt = _now;
    _guard.opened(_now, more: _q?.more ?? false);
  }

  void _suspect() {
    if (!_on) return;
    _errT ??= Timer(const Duration(seconds: 2), () {
      _errT = null;
      if (_movedAt == 0 || _now - _movedAt > 1500) _fail(broken: true);
    });
  }

  void _fail({required bool broken}) {
    var q = _q;
    if (q == null || !_on) return;
    // it played well for a while: a new problem starts with all copies again
    if (_guard.shown && _now - _openedAt > 5 * 60 * 1000) q = _q = CopyQueue(q.current, Engine.liveCopies(q.current));
    // checked once more in the background and left out on this internet if it really doesn't answer
    if (broken) unawaited(Engine.channelFailed(q.current.id));
    final n = q.next(retry: broken);
    if (n != null) {
      _opened();
      play(n);
      return;
    }
    stop(); // the last copy: stay on it, no more hopping
    if (broken) {
      Problems.channelResult(false);
      gaveUp();
    }
  }

  void dispose() {
    stop();
    _tick.cancel();
    for (final s in _subs) {
      s.cancel();
    }
  }
}
