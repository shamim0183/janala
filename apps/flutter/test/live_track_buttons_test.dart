import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/live_track_buttons.dart';
import 'package:media_kit/media_kit.dart';

Tracks _t(int audio, int subs) => Tracks(
      audio: [AudioTrack.auto(), AudioTrack.no(), for (var i = 1; i <= audio; i++) AudioTrack('$i', null, null)],
      subtitle: [SubtitleTrack.auto(), SubtitleTrack.no(), for (var i = 1; i <= subs; i++) SubtitleTrack('$i', null, null)],
    );

void main() {
  test('one audio and no subtitle: no buttons; a button comes with its track', () {
    var n = 0;
    final b = LiveTrackButtons(() => n++);
    b.see(_t(1, 0));
    expect((b.audio, b.subs, n), (false, false, 0));
    b.see(_t(2, 0));
    expect((b.audio, b.subs, n), (true, false, 1));
    b.see(_t(2, 1));
    expect((b.audio, b.subs, n), (true, true, 2));
    b.dispose();
  });

  test('gone for a moment: the button stays; gone for good: it goes; another channel: at once', () {
    fakeAsync((a) {
      final b = LiveTrackButtons(() {});
      b.see(_t(2, 1));
      b.see(_t(0, 0));
      a.elapse(const Duration(seconds: 3));
      b.see(_t(2, 1));
      a.elapse(const Duration(seconds: 9));
      expect((b.audio, b.subs), (true, true));
      b.see(_t(1, 1));
      a.elapse(const Duration(seconds: 5));
      expect((b.audio, b.subs), (false, true));
      b.reset();
      expect((b.audio, b.subs), (false, false));
      b.dispose();
    });
  });
}
