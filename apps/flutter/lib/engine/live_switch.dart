/// Live TV: when a channel doesn't open or keeps stalling, the same channel from the next server plays by itself.
/// Every copy is tried at most once per pick, four openings in all (no endless hopping). Used by the small and the full-screen player.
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

  /// stands still, or never came
  bool stuck(int now) {
    final s = _since;
    return s != null && now - s >= (shown ? stopMs : _startMs);
  }

  /// stops again and again
  bool stutters(int now) {
    _stops.removeWhere((t) => now - t > windowMs);
    return _stops.length >= maxStops;
  }

  bool bad(int now) => stuck(now) || stutters(now);
}

/// Why a copy failed: it stutters (stops again and again) · it stands still or never came · it can't be opened or ended.
enum LiveFail { slow, stall, broken }

/// Which copy of a channel plays after one failed. A copy that did play gets a fresh link once (its session may have run
/// out), then the other servers' copies follow, each once and at most [max] openings in all, so a channel that is off ends
/// with a message instead of loading for ever. Same rules as Normal Janala (CopyTries in packages/core/src/stall.ts).
class CopyTries {
  CopyTries(this.current, List<Channel> copies, {this.max = 4}) : _left = [for (final c in copies) if (c.url != current.url) c];
  Channel current;
  final int max;
  final List<Channel> _left;
  int _opened = 1;
  bool _again = false;
  bool get more => _opened < max && _left.isNotEmpty;

  /// what to play after [current] failed; null = nothing left
  Channel? next(LiveFail why, {required bool played}) {
    if (_opened >= max) return null;
    if (!_again && why != LiveFail.slow && (played || (_left.isEmpty && why == LiveFail.broken))) {
      _again = true;
    } else {
      if (_left.isEmpty) return null;
      current = _left.removeAt(0);
      _again = false;
    }
    _opened++;
    return current;
  }
}

/// Watches one player while it shows live TV.
class LiveWatch {
  LiveWatch(
    this.player, {
    required this.play,
    required this.gaveUp,
    this.copiesOf = Engine.liveCopies,
    this.reportFailed = Engine.channelFailed,
    this.reportCopy = Engine.copyFailed,
  }) {
    _subs = [
      player.stream.buffering.listen(_buffering),
      player.stream.position.listen((p) {
        if (p <= Duration.zero || p == _pos) return;
        _pos = p;
        _markPlaying();
      }),
      // Some BDIX live TS/HLS streams render frames (width > 0) before mpv advances position;
      // count first rendered frame while actively playing so working streams are not killed.
      player.stream.width.listen((w) {
        if ((w ?? 0) <= 0 || !_on || !player.state.playing) return;
        _markPlaying();
      }),
      // mpv also reports small, harmless errors here: only when the picture isn't moving 2 s later it counts
      player.stream.error.listen((_) => _suspect()),
      player.stream.completed.listen((v) {
        if (v) _suspect(); // a live channel never ends: the server closed it
      }),
    ];
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_on || _resolving) return;
      if (!player.state.playing) return _guard.idle(_now);
      // a picture that stands still counts even when the player doesn't call it buffering (a server that cuts every piece)
      if (_movedAt != 0 && _now - _movedAt >= 2000) _buffering(true);
      if (_guard.stuck(_now)) {
        _fail(LiveFail.stall);
      } else if (!_slowOk && _guard.stutters(_now)) {
        _fail(LiveFail.slow);
      }
    });
  }

  final Player player;

  /// open this copy of the channel (a fresh link is asked for there)
  final void Function(Channel c) play;

  /// no copy plays
  final void Function() gaveUp;

  /// the same channel on the other servers; tests give their own
  final List<Channel> Function(Channel c) copiesOf;
  final Future<void> Function(String id) reportFailed;

  /// this copy gave no picture, or (slow) stops again and again: its other servers go first next time
  final Future<void> Function(Channel c, {required bool slow}) reportCopy;

  late final List<StreamSubscription> _subs;
  late final Timer _tick;
  Timer? _errT;
  final _guard = StallGuard();
  CopyTries? _q;
  bool _on = false;
  bool _resolving = false;
  bool _paused = false;

  /// nothing better than this stuttering copy: stay on it
  bool _slowOk = false;
  int _openedAt = 0;
  Duration _pos = Duration.zero;
  int _movedAt = 0;
  static final _clock = Stopwatch()..start();
  int get _now => _clock.elapsedMilliseconds;

  void _markPlaying() {
    if (_on && _movedAt == 0) {
      Problems.channelResult(true);
      if (current case final c?) Engine.channelPlayed(c);
    }
    _movedAt = _now;
    _guard.moved(_now);
  }

  void _buffering(bool on) {
    _guard.buffering(on, _now);
    if (on) ChannelHealth.calm(); // the check keeps off the line until the picture moves again
  }

  /// the copy on screen (it can differ from the one picked)
  Channel? get current => _q?.current;

  /// the viewer picked a channel
  void picked(Channel c) {
    _q = CopyTries(c, copiesOf(c));
    _on = true;
    _resolving = false;
    _paused = false;
    ChannelHealth.calm();
    _opened();
  }

  /// URL/token resolution is in flight: don't burn the stream startup timeout or treat prior stream errors as broken.
  void opening() {
    if (!_on) return;
    _resolving = true;
    _errT?.cancel();
    _errT = null;
  }

  /// Stream URL is ready and handed to mpv: start the fresh startup window now.
  void openedStream() {
    if (!_on) return;
    _resolving = false;
    _paused = false;
    _opened();
  }

  /// URL/token fetch or player.open() threw: try the next server copy instead of immediately giving up.
  void openFailed() {
    _resolving = false;
    if (_on && !_paused) _fail(LiveFail.broken);
  }

  /// Inline player hidden or paused (e.g. fullscreen player opened): ignore errors and stall ticks until resume().
  void idle() {
    _paused = true;
    _errT?.cancel();
    _errT = null;
    _guard.idle(_now);
  }

  /// Inline player visible again: resume stall & error watching cleanly.
  void resume() {
    _paused = false;
    _guard.idle(_now);
  }

  void stop() {
    _on = false;
    _resolving = false;
    _paused = false;
    _errT?.cancel();
    _errT = null;
  }

  void _opened() {
    _errT?.cancel();
    _errT = null;
    _pos = Duration.zero;
    _movedAt = 0;
    _slowOk = false;
    _openedAt = _now;
    _guard.opened(_now, more: _q?.more ?? false);
  }

  void _suspect() {
    if (!_on || _resolving || _paused) return;
    _errT ??= Timer(const Duration(seconds: 2), () {
      _errT = null;
      if (!_on || _resolving || _paused) return;
      if (_movedAt == 0 || _now - _movedAt > 1500) _fail(LiveFail.broken);
    });
  }

  void _fail(LiveFail why) {
    var q = _q;
    if (q == null || !_on) return;
    final played = _guard.shown;
    // it played well for a while: a new problem starts with all copies again
    if (played && _now - _openedAt > 5 * 60 * 1000) q = _q = CopyTries(q.current, copiesOf(q.current));
    // checked once more in the background and left out on this internet if it really doesn't answer
    if (!played) unawaited(reportFailed(q.current.id));
    if (!played || why == LiveFail.slow) unawaited(reportCopy(q.current, slow: why == LiveFail.slow));
    final n = q.next(why, played: played);
    if (n != null) {
      _opened();
      play(n);
      return;
    }
    if (why == LiveFail.slow) {
      _slowOk = true;
      return;
    }
    stop();
    Problems.channelResult(false);
    gaveUp();
  }

  void dispose() {
    stop();
    _tick.cancel();
    for (final s in _subs) {
      s.cancel();
    }
  }
}
