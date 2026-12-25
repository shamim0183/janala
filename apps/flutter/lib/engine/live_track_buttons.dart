import 'dart:async';

import 'package:media_kit/media_kit.dart';

/// Live TV: which of the Audio and Subtitles buttons the channel on screen needs. Tracks come some seconds after the
/// picture and go away for a moment when the same channel opens again, so a button comes at once and goes only when it
/// is still not needed after [wait]. (Normal: JanalaVlcActivity.trackButtons)
class LiveTrackButtons {
  LiveTrackButtons(this.changed, {this.wait = const Duration(seconds: 4)});
  final void Function() changed;
  final Duration wait;
  bool audio = false, subs = false;
  bool _wantAudio = false, _wantSubs = false;
  Timer? _off;

  static bool _real(String id) => id != 'auto' && id != 'no';

  void see(Tracks t) {
    _wantAudio = t.audio.where((a) => _real(a.id)).length > 1;
    _wantSubs = t.subtitle.any((s) => _real(s.id));
    _set(audio || _wantAudio, subs || _wantSubs);
    if (audio == _wantAudio && subs == _wantSubs) {
      _off?.cancel();
      _off = null;
    } else {
      _off ??= Timer(wait, () {
        _off = null;
        _set(_wantAudio, _wantSubs);
      });
    }
  }

  /// another channel
  void reset() {
    _off?.cancel();
    _off = null;
    _set(false, false);
  }

  void _set(bool a, bool s) {
    if (a == audio && s == subs) return;
    audio = a;
    subs = s;
    changed();
  }

  void dispose() => _off?.cancel();
}
