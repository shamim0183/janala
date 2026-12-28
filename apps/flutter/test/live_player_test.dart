import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/live_switch.dart';
import 'package:janala_next/engine/live_track_buttons.dart';
import 'package:media_kit/media_kit.dart';

/// The live switching with the real player engine (libmpv) against channels as bad as real ones (Normal's LivePlayerTest):
/// good · dead (404) · silent (never answers) · hang (the fourth piece it sends stops halfway) · drop (from the fourth
/// piece on every connection is cut before any video). The list moves on like a live one.
/// Runs where libmpv is installed (CI sets JANALA_MPV).
class FakeStreams {
  late final ServerSocket _s;
  final _stuck = <Socket>[];
  final _age = Stopwatch()..start();
  final _first = <String, int>{};
  final _ts = [for (var i = 0; i < 3; i++) File('test/live/a$i.ts').readAsBytesSync()];

  final _multi = [for (var i = 0; i < 3; i++) File('test/live/m$i.ts').readAsBytesSync()]; // two audio tracks and a subtitle

  Future<void> start() async {
    _s = await ServerSocket.bind('127.0.0.1', 0);
    _s.listen((c) {
      c.done.catchError((_) {});
      final head = <int>[];
      var done = false;
      c.listen((d) async {
        head.addAll(d);
        final text = String.fromCharCodes(head);
        if (done || !text.contains('\r\n\r\n')) return;
        done = true;
        try {
          await _answer(c, text.split(' ')[1].split('/'));
        } catch (_) {}
      }, onError: (_) {});
    });
  }

  String url(String kind) => 'http://127.0.0.1:${_s.port}/$kind/live.m3u8';

  Future<void> _answer(Socket c, List<String> p) async {
    final kind = p[1], file = p[2].split('?').first;
    if (kind == 'silent') return _stuck.add(c);
    if (kind == 'dead') {
      c.write('HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n');
      return c.close();
    }
    if (file.endsWith('.m3u8')) {
      final b = StringBuffer('#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2\n');
      final from = _age.elapsed.inSeconds ~/ 2;
      b.write('#EXT-X-MEDIA-SEQUENCE:$from\n#EXT-X-DISCONTINUITY-SEQUENCE:${(from + 2) ~/ 3}\n');
      for (var i = from; i < from + 5; i++) {
        b.write('${i % 3 == 0 ? '#EXT-X-DISCONTINUITY\n' : ''}#EXTINF:2.0,\n$i.ts\n');
      }
      c.write('HTTP/1.1 200 OK\r\nContent-Type: application/x-mpegURL\r\nContent-Length: ${b.length}\r\nConnection: close\r\n\r\n$b');
      return c.close();
    }
    final n = int.parse(file.split('.').first), d = (kind == 'multi' ? _multi : _ts)[n % 3];
    final bad = n >= (_first[kind] ??= n) + 3 && (kind == 'hang' || kind == 'drop');
    c.write('HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\nContent-Length: ${d.length}\r\nConnection: close\r\n\r\n');
    c.add(!bad ? d : d.sublist(0, kind == 'drop' ? 0 : d.length ~/ 3));
    await c.flush();
    if (bad && kind == 'hang') return _stuck.add(c);
    c.destroy();
  }

  Future<void> stop() async {
    for (final c in _stuck) {
      c.destroy();
    }
    await _s.close();
  }
}

void main() {
  final lib = Platform.environment['JANALA_MPV'];
  final skip = lib == null ? 'needs libmpv: JANALA_MPV=/path/to/libmpv.so.2' : null;

  late FakeStreams streams;
  late Player player;
  late LiveWatch watch;
  late List<String> opened;
  var gaveUp = false;
  var longest = 0; // ms the app didn't answer
  late Timer beat;

  setUpAll(() {
    if (lib != null) MediaKit.ensureInitialized(libmpv: lib);
  });

  Future<void> pick(List<String> kinds) async {
    final copies = [for (final (i, k) in kinds.indexed) Channel(id: '$i', serverId: 's', name: 'C', url: '${streams.url(k)}?$i')];
    watch = LiveWatch(
      player,
      play: (c) {
        opened.add(c.url.split('/')[3]);
        unawaited(player.open(Media(c.url)));
      },
      gaveUp: () => gaveUp = true,
      copiesOf: (_) => copies,
      reportFailed: (_) async {},
      reportCopy: (_, {required slow}) async {},
    );
    watch.picked(copies.first);
    await player.open(Media(copies.first.url));
  }

  Future<bool> until(int seconds, bool Function() ok) async {
    for (var i = 0; i < seconds * 10 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return ok();
  }

  setUp(() async {
    if (lib == null) return;
    streams = FakeStreams();
    await streams.start();
    player = Player();
    final p = player.platform as NativePlayer;
    await p.setProperty('ao', 'null');
    await p.setProperty('vo', 'null');
    opened = [];
    gaveUp = false;
    longest = 0;
    final w = Stopwatch()..start();
    beat = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (w.elapsedMilliseconds > longest) longest = w.elapsedMilliseconds;
      w.reset();
    });
  });

  tearDown(() async {
    if (lib == null) return;
    watch.dispose();
    await player.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    beat.cancel();
    await streams.stop();
    expect(longest, lessThan(2500), reason: 'the app froze for $longest ms');
  });

  Future<void> movesOn(String from) async {
    await pick([from, 'good']);
    expect(await until(45, () => opened.isNotEmpty && opened.last == 'good'), isTrue, reason: 'opened $opened');
    final at = player.state.position;
    expect(await until(15, () => player.state.position > Duration.zero && player.state.position != at), isTrue, reason: 'stands still, opened $opened');
    expect(gaveUp, isFalse);
  }

  const wait = Timeout(Duration(seconds: 90));
  test('a hanging copy: the next server plays', () => movesOn('hang'), skip: skip, timeout: wait);
  test('a cut copy: the next server plays', () => movesOn('drop'), skip: skip, timeout: wait);
  test('a silent copy: the next server plays', () => movesOn('silent'), skip: skip, timeout: wait);
  test('Audio and Subtitles buttons only for a channel that has a choice', () async {
    final b = LiveTrackButtons(() {});
    final sub = player.stream.tracks.listen(b.see);
    await pick(['good']);
    expect(await until(20, () => player.state.tracks.audio.length == 3), isTrue); // auto, no and its own
    expect(await until(7, () => b.audio || b.subs), isFalse); // over a join in the stream
    await pick(['multi']);
    expect(await until(20, () => b.audio && b.subs), isTrue, reason: '${player.state.tracks}');
    await pick(['multi']); // the same channel opens again: the buttons stay
    expect(await until(3, () => !b.audio || !b.subs), isFalse);
    await pick(['good']);
    expect(await until(20, () => !b.audio && !b.subs), isTrue, reason: '${player.state.tracks}');
    await sub.cancel();
    b.dispose();
  }, skip: skip, timeout: wait);
  test('a dead channel ends with the message after four openings', () async {
    await pick(['dead', 'dead', 'dead', 'dead', 'dead', 'dead']);
    expect(await until(60, () => gaveUp), isTrue);
    expect(opened.length, 3);
  }, skip: skip, timeout: wait);
}
