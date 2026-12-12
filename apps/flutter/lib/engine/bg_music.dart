/// Mild looping background theme music for Janala Next (Android Phone/TV, Windows PC, iOS).
/// Uses the already-bundled media_kit Player — zero extra dependencies.
/// Auto-pauses whenever a movie, series, or Live TV plays or when the app goes to background.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'engine.dart';

class BgMusic {
  static const _prefKey = 'bg:music';
  static const _volPrefKey = 'bg:music-vol';

  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);
  static final ValueNotifier<String> level = ValueNotifier<String>('med');

  static Player? _player;
  static bool _loaded = false;
  static bool _started = false;
  static bool _videoActive = false;
  static bool _appBackgrounded = false;
  static Timer? _fadeTimer;

  /// mpv uses a perceptual volume curve, so 48 matches web HTMLAudio ~0.20.
  static double get _targetVol => switch (level.value) {
        'low' => 28.0,
        'high' => 72.0,
        _ => 48.0,
      };

  /// Reads saved mute/unmute & volume level preferences (defaults to ON / Medium).
  static void load() {
    try {
      enabled.value = Engine.prefs.getBool(_prefKey) ?? true;
      final savedLv = Engine.prefs.getString(_volPrefKey) ?? 'med';
      level.value = (savedLv == 'low' || savedLv == 'med' || savedLv == 'high') ? savedLv : 'med';
    } catch (_) {
      enabled.value = true;
      level.value = 'med';
    }
  }

  /// Starts ambient music once the app shell is ready (after the splash intro chime).
  static void start() {
    _started = true;
    _sync();
  }

  /// Turns background theme music on or off and persists the user's choice.
  static void setEnabled(bool on) {
    if (enabled.value == on) return;
    enabled.value = on;
    try {
      Engine.prefs.setBool(_prefKey, on);
    } catch (_) {}
    _sync();
  }

  static void toggle() => setEnabled(!enabled.value);

  /// Updates volume level ('low' | 'med' | 'high') and applies live immediately.
  static void setLevel(String lv) {
    final clean = (lv == 'low' || lv == 'med' || lv == 'high') ? lv : 'med';
    if (level.value == clean) return;
    level.value = clean;
    try {
      Engine.prefs.setString(_volPrefKey, clean);
    } catch (_) {}
    if (_shouldPlay && _player != null) {
      _fadeTimer?.cancel();
      try {
        _player!.setVolume(_targetVol);
      } catch (_) {}
    }
  }

  /// Called by PlayerScreen when playback (movie, series, or Live TV) starts or ends.
  static void setVideoActive(bool active) {
    if (_videoActive == active) return;
    _videoActive = active;
    _sync();
  }

  /// Called by Shell lifecycle observer when the app is minimized or resumed.
  static void setAppBackgrounded(bool bg) {
    if (_appBackgrounded == bg) return;
    _appBackgrounded = bg;
    _sync();
  }

  static bool get _shouldPlay => _started && enabled.value && !_videoActive && !_appBackgrounded;

  static Future<void> _sync() async {
    _fadeTimer?.cancel();
    _fadeTimer = null;

    if (_shouldPlay) {
      try {
        _player ??= Player();
        final p = _player!;
        if (!_loaded) {
          _loaded = true;
          await p.setVolume(0);
          await p.setPlaylistMode(PlaylistMode.single);
          await p.open(Media('asset:///assets/ambient.mp3'), play: true);
        } else {
          await p.setVolume(0);
          await p.play();
        }
        _fadeIn(p);
      } catch (_) {
        // Silently skip if the device audio driver rejects playback
      }
    } else {
      try {
        await _player?.pause();
      } catch (_) {}
    }
  }

  static void _fadeIn(Player p) {
    _fadeTimer?.cancel();
    var step = 0;
    const steps = 10;
    _fadeTimer = Timer.periodic(const Duration(milliseconds: 65), (timer) {
      step++;
      if (!_shouldPlay) {
        timer.cancel();
        return;
      }
      final target = _targetVol;
      final v = (target * step / steps).clamp(0.0, target);
      try {
        p.setVolume(v);
      } catch (_) {}
      if (step >= steps) {
        timer.cancel();
      }
    });
  }

  static void dispose() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    try {
      _player?.dispose();
    } catch (_) {}
    _player = null;
    _loaded = false;
    _started = false;
  }
}
