/// Mild looping background theme music for Janala Next (Android Phone/TV, Windows PC, iOS).
/// Uses the already-bundled media_kit Player — zero extra dependencies.
/// Auto-pauses during movies/Live TV, when backgrounded, or after 2.5 minutes of inactivity.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'engine.dart';
import 'sleep_timer.dart';

class BgMusic {
  static const _prefKey = 'bg:music';
  static const _volPrefKey = 'bg:music-vol';
  static const _idleDuration = Duration(seconds: 150); // 2.5 minutes

  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);
  static final ValueNotifier<String> level = ValueNotifier<String>('med');

  static Player? _player;
  static bool _loaded = false;
  static bool _started = false;
  static bool _videoActive = false;
  static bool _appBackgrounded = false;
  static bool _isIdle = false;
  static int _lastActivityMs = 0;
  static Timer? _fadeTimer;
  static Timer? _idleTimer;

  /// mpv uses a perceptual volume curve, so 48 matches web HTMLAudio ~0.20.
  static double get _targetVol => switch (level.value) {
        'low' => 28.0,
        'high' => 72.0,
        _ => 48.0,
      };

  /// Reads saved mute/unmute & volume level preferences (defaults to OFF on low-RAM / TV devices to save a libmpv instance).
  static void load() {
    try {
      enabled.value = Engine.prefs.getBool(_prefKey) ?? !Engine.constrained;
      final savedLv = Engine.prefs.getString(_volPrefKey) ?? 'med';
      level.value = (savedLv == 'low' || savedLv == 'med' || savedLv == 'high') ? savedLv : 'med';
    } catch (_) {
      enabled.value = !Engine.constrained;
      level.value = 'med';
    }
  }

  /// Starts ambient music once the app shell is ready (after the splash intro chime).
  static void start() {
    _started = true;
    _isIdle = false;
    _scheduleIdle();
    _sync();
  }

  /// Throttled activity ping from touch, mouse, or TV remote keys (zero lag during rapid scrolling).
  static void recordActivity() {
    final slept = SleepTimer.asleep;
    SleepTimer.wake(); // somebody is here again
    if (!_started) return;
    if (slept) _isIdle = true; // the music comes back below
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!_isIdle && now - _lastActivityMs < 2500) return;
    _lastActivityMs = now;
    final wasIdle = _isIdle;
    _isIdle = false;
    _scheduleIdle();
    if (wasIdle) _sync();
  }

  static void _scheduleIdle() {
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleDuration, () {
      if (_isIdle) return;
      _isIdle = true;
      _fadeOutAndPause();
    });
  }

  /// Turns background theme music on or off and persists the user's choice.
  static void setEnabled(bool on) {
    if (enabled.value == on) return;
    enabled.value = on;
    _isIdle = false;
    if (on) _scheduleIdle();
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
    _isIdle = false;
    _scheduleIdle();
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
  static void setVideoActive(bool active) => hold(_playerHolder, active);

  /// Every picture that is playing keeps the music quiet (the big player, Live TV's small player…): the music
  /// comes back only when none is left, so one player stopping never restarts it under another.
  static final _holders = <Object>{};
  static final Object _playerHolder = Object();
  static void hold(Object who, bool playing) {
    if (playing) {
      _holders.add(who);
    } else {
      _holders.remove(who);
    }
    final active = _holders.isNotEmpty;
    if (_videoActive == active) return;
    _videoActive = active;
    if (!active) {
      _isIdle = false;
      _scheduleIdle();
    }
    _sync();
  }

  /// Called by Shell lifecycle observer when the app is minimized or resumed.
  static void setAppBackgrounded(bool bg) {
    if (_appBackgrounded == bg) return;
    _appBackgrounded = bg;
    if (!bg) {
      _isIdle = false;
      _scheduleIdle();
    }
    _sync();
  }

  static bool get _shouldPlay => _started && enabled.value && !_videoActive && !_appBackgrounded && !_isIdle && !SleepTimer.asleep;

  static Future<void> _sync() async {
    _fadeTimer?.cancel();
    _fadeTimer = null;

    if (_shouldPlay) {
      try {
        if (_player == null) {
          _player = Player(
            configuration: const PlayerConfiguration(
              bufferSize: 2 * 1024 * 1024, // 2 MB lightweight buffer (safe on all Android TVs)
              title: 'Janala Music',
            ),
          );
          _loaded = false;
        }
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
      // On 2 GB RAM Android TVs, release the audio player completely while video/Live TV is playing
      // so the video decoder has maximum native memory.
      if (Engine.tv && _videoActive && _player != null) {
        try {
          await _player?.dispose();
        } catch (_) {}
        _player = null;
        _loaded = false;
      } else {
        try {
          await _player?.pause();
        } catch (_) {}
      }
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

  static void _fadeOutAndPause() {
    final p = _player;
    if (p == null) return;
    _fadeTimer?.cancel();
    var step = 0;
    const steps = 10;
    final startVol = _targetVol;
    _fadeTimer = Timer.periodic(const Duration(milliseconds: 80), (timer) {
      step++;
      if (_shouldPlay) {
        timer.cancel();
        return;
      }
      final v = (startVol * (1.0 - step / steps)).clamp(0.0, startVol);
      try {
        p.setVolume(v);
      } catch (_) {}
      if (step >= steps) {
        timer.cancel();
        try {
          p.pause();
        } catch (_) {}
      }
    });
  }

  static void dispose() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    _idleTimer?.cancel();
    _idleTimer = null;
    try {
      _player?.dispose();
    } catch (_) {}
    _player = null;
    _loaded = false;
    _started = false;
  }
}
