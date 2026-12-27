/// Android: a phone, WhatsApp or Messenger call pauses the video, and it goes on when the call ends. The Android side
/// (tool/android/SoundFocus.java) hears about the call and decides; this side tells it whether something plays and does
/// what it says. Other systems: nothing happens here.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SoundFocus {
  SoundFocus._(this._play, this._pause);
  final VoidCallback _play, _pause;

  static const _ch = MethodChannel('net.janala.next/focus');
  static final _playing = <SoundFocus>{};
  static List<SoundFocus> _held = [];
  static bool _listening = false;

  /// [playing]: the player's own news; [play] is called after the call only when it was this player that the call paused.
  /// Call the result when the player closes.
  static VoidCallback follow(Stream<bool> playing, {required VoidCallback play, required VoidCallback pause}) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return () {};
    if (!_listening) {
      _listening = true;
      _ch.setMethodCallHandler(_said);
    }
    final me = SoundFocus._(play, pause);
    final sub = playing.listen((on) => _set(me, on));
    return () {
      sub.cancel();
      _held.remove(me);
      _set(me, false);
    };
  }

  static void _set(SoundFocus s, bool on) {
    final before = _playing.isNotEmpty;
    on ? _playing.add(s) : _playing.remove(s);
    // "on" also when it already was: the viewer pressing play during a call must be known
    if (on || before != _playing.isNotEmpty) _ch.invokeMethod('playing', on).catchError((_) => null);
  }

  static Future<void> _said(MethodCall call) async {
    if (call.method == 'pause') {
      _held = [..._playing];
      for (final s in _held) {
        s._pause();
      }
    } else if (call.method == 'play') {
      final l = _held;
      _held = [];
      for (final s in l) {
        s._play();
      }
    }
  }
}
