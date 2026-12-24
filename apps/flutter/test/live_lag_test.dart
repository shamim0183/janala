import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/connectors.dart';
import 'package:janala_next/core/http.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/channel_health.dart';
import 'package:janala_next/engine/channel_video.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/engine/live_switch.dart';

Channel ch(String name, String url, {String? id}) => Channel(id: id ?? name, serverId: 's', name: name, url: url);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('background checks share one channel list; playing always asks for a fresh link', () async {
    var lists = 0;
    final ctx = Ctx((req) async {
      lists++;
      return HttpRes(200, req.url, jsonEncode([for (var i = 0; i < 50; i++) {'id': i, 'name': 'C$i', 'url': 'http://p/$i.m3u8?session=$lists'}]));
    });
    final s = ServerEntry.fromJson({'id': 's', 'name': 's', 'url': 'http://p', 'kind': 'livetv', 'enabled': true});
    const age = Duration(seconds: 60);
    final urls = await Future.wait([for (var i = 0; i < 50; i++) freshChannelUrl(ctx, s, ch('C$i', 'old', id: '$i'), maxAge: age)]);
    expect(lists, 1);
    expect(urls[7], 'http://p/7.m3u8?session=1');
    expect(await freshChannelUrl(ctx, s, ch('C7', 'old', id: '7')), 'http://p/7.m3u8?session=2');
    expect(lists, 2);
  });

  test('channel checks wait while a picture starts and go on afterwards', () async {
    final all = [for (var i = 0; i < 30; i++) ch('C$i', 'http://h/$i.m3u8')];
    var n = 0;
    final run = ChannelHealth.run(all, (c) async {
      n++;
      if (n == 5) ChannelHealth.paused.value = true;
      await Future<void>.delayed(const Duration(milliseconds: 1));
      return (ms: 5, answered: true);
    }, workers: 3, onChange: () {}).catchError((_) {}); // no storage in tests
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final held = n;
    expect(held, lessThanOrEqualTo(7)); // only the ones already on their way finish
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(n, held);
    ChannelHealth.paused.value = false;
    await run;
    expect(n, 30);
  });

  test('a channel plays the whole time: the check still ends, one question at a time', () async {
    ChannelHealth.calmFor = const Duration(milliseconds: 200);
    ChannelHealth.every = const Duration(milliseconds: 5);
    final all = [for (var i = 0; i < 30; i++) ch('W$i', 'http://w/$i.m3u8')];
    ChannelHealth.paused.value = true;
    var n = 0, now = 0, most = 0;
    final run = ChannelHealth.run(all, (c) async {
      n++;
      now++;
      if (now > most) most = now;
      await Future<void>.delayed(const Duration(milliseconds: 1));
      now--;
      return (ms: 5, answered: true);
    }, workers: 8, onChange: () {}).catchError((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(n, 0);
    await run.timeout(const Duration(seconds: 5));
    expect(n, 30);
    expect(most, lessThanOrEqualTo(2));
    ChannelHealth.paused.value = false;
    ChannelHealth.calmFor = const Duration(seconds: 15);
    ChannelHealth.every = const Duration(seconds: 2);
  });

  test('favourites are checked first, with their video', () async {
    final all = [for (var i = 0; i < 20; i++) ch('F$i', 'http://f/$i.m3u8')];
    final asked = <String>[];
    Future<Probed> ask(Channel c, String how) async {
      asked.add(how + c.name);
      return (ms: 5, answered: true);
    }

    await ChannelHealth.run(all, (c) => ask(c, ''), workers: 1, onChange: () {}, order: (c) => c.name == 'F13' ? 0 : 1, probeVideo: (c) => ask(c, 'video '))
        .catchError((_) {});
    expect(asked.first, 'video F13');
    expect(asked.length, 20);
  });

  test('the player got no picture although the playlist answers: dimmed until it plays', () async {
    final all = [for (var i = 0; i < 4; i++) ch('P$i', 'http://p/$i.m3u8')];
    Future<Probed> up(Channel c) async => (ms: 5, answered: true);
    await ChannelHealth.run(all, up, workers: 2, onChange: () {}).catchError((_) {});
    await ChannelHealth.copyFailed(all[0], slow: false, probe: (c) async => (ms: null, answered: false), all: all);
    expect(ChannelHealth.playsHere(all[0]), isTrue); // the line was down
    await ChannelHealth.copyFailed(all[0], slow: false, probe: up, all: all);
    await ChannelHealth.copyFailed(all[1], slow: true, probe: up, all: all);
    expect(ChannelHealth.playsHere(all[0]), isFalse);
    expect(ChannelHealth.state(all[0]), isTrue); // still in the list
    expect(ChannelHealth.speed(all[1]), 2);
    ChannelHealth.mark(all[0], 5); // the playlist answers again
    expect(ChannelHealth.playsHere(all[0]), isFalse);
    ChannelHealth.played(all[0]);
    expect(ChannelHealth.playsHere(all[0]), isTrue);
  });

  test('a playlist without video behind it', () async {
    HttpFn server(Map<String, int> codes) =>
        (r) async => HttpRes(codes[Uri.parse(r.url).path] ?? 404, r.url, '#EXTM3U\n#EXTINF:2,\n1.ts\n#EXTINF:2,\n2.ts\n');
    const media = '#EXTM3U\n#EXTINF:2,\n1.ts\n#EXTINF:2,\n2.ts\n', master = '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow.m3u8\n';
    expect(await videoAnswers(server({'/2.ts': 206}), 'http://h/a.m3u8', media), isTrue);
    expect(await videoAnswers(server({}), 'http://h/a.m3u8', media), isFalse);
    expect(await videoAnswers(server({'/low.m3u8': 200, '/2.ts': 200}), 'http://h/a.m3u8', master), isTrue);
    expect(await videoAnswers(server({'/low.m3u8': 200}), 'http://h/a.m3u8', master), isFalse);
    expect(await videoAnswers((_) async => throw Exception('timeout'), 'http://h/a.m3u8', media), isTrue);
  });

  test('a new session code is still the same channel; a channel number is not dropped', () {
    expect(ChannelHealth.stableUrl('http://h/5/index.m3u8?session=abc'), 'http://h/5/index.m3u8');
    expect(ChannelHealth.stableUrl('http://h/play?id=5&Token=abc'), 'http://h/play?id=5');
    expect(ChannelHealth.stableUrl('http://h/play?id=5'), 'http://h/play?id=5');
  });

  test('same channel, different spelling → same key', () {
    expect(liveKey(ch('01. T Sports HD', 'a')), liveKey(ch('T Sports (1080p)', 'b')));
    expect(liveKey(ch('ATN Bangla', 'a')), isNot(liveKey(ch('ATN News', 'b'))));
  });

  group('StallGuard', () {
    test('never starts → bad after 12 s; a slow start is fine', () {
      final g = StallGuard()..opened(0);
      expect(g.bad(11000), false);
      expect(g.bad(12000), true);
      g.opened(0, more: true); // the same channel is on another server too
      expect(g.bad(7000), false);
      expect(g.bad(8000), true);
      g.opened(20000);
      g.moved(30000);
      expect(g.bad(60000), false);
    });
    test('short stops now and then are fine, four in a minute or one long stop are not', () {
      final g = StallGuard()..opened(0);
      g.moved(1000);
      for (final at in [5000, 40000, 80000, 120000, 160000]) {
        g.buffering(true, at);
        expect(g.bad(at + 2000), false);
        g.moved(at + 2000);
      }
      for (final at in [300000, 310000, 320000, 330000]) {
        g.buffering(true, at);
        g.moved(at + 1000);
      }
      expect(g.bad(331000), true);
      g.opened(400000);
      g.moved(401000);
      g.buffering(true, 500000);
      expect(g.bad(509000), false);
      expect(g.bad(510000), true);
    });
    test('time spent paused does not count', () {
      final g = StallGuard()..opened(0);
      for (var t = 1000; t <= 60000; t += 1000) {
        g.idle(t);
      }
      expect(g.bad(61000), false);
    });
  });

  test('CopyTries: every copy once, four openings at most, a fresh link after a copy that did play', () {
    final all = [for (var i = 0; i < 9; i++) ch('A$i', 'u$i')];
    final dead = CopyTries(all[0], all);
    expect([for (var i = 0; i < 4; i++) dead.next(LiveFail.broken, played: false)], [all[1], all[2], all[3], null]);
    final two = CopyTries(all[0], all.sublist(0, 2));
    expect([for (var i = 0; i < 3; i++) two.next(LiveFail.stall, played: i < 2)], [all[0], all[1], null]);
    final one = CopyTries(all[0], [all[0]]);
    expect(one.next(LiveFail.stall, played: false), null);
    expect(one.next(LiveFail.broken, played: false), all[0]);
    expect(one.next(LiveFail.broken, played: false), null);
    expect(CopyTries(all[0], [all[0]]).next(LiveFail.slow, played: true), null);
  });

  test('a channel works only when its playlist really lists video', () {
    expect(isPlaylist('#EXTM3U\n#EXTINF:6,\na.ts'), isTrue);
    expect(isPlaylist('\uFEFF#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow.m3u8'), isTrue);
    for (final bad in ['', '#EXTM3U\n#EXT-X-TARGETDURATION:6\n', '{"error":"offline"}', '<html>login</html>', 'Stream not found']) {
      expect(isPlaylist(bad), isFalse, reason: bad);
    }
  });

  test('check: quick channels before slow ones; a server that answers is not written off for two channels off air', () async {
    final all = [for (var i = 0; i < 40; i++) ch('D$i', 'http://live/$i.m3u8'), for (var i = 0; i < 40; i++) ch('E$i', 'http://silent/$i.m3u8')];
    var silent = 0;
    await ChannelHealth.run(all, (c) async {
      if (c.url.contains('silent')) {
        silent++;
        return (ms: null, answered: false);
      }
      final i = int.parse(c.name.substring(1));
      return (ms: i < 10 ? null : i < 20 ? 50 : 2000, answered: true); // the first ten are off air
    }, workers: 3, onChange: () {}).catchError((_) {});
    expect(all.where(ChannelHealth.playsHere).length, 30);
    expect(silent, 2);
    expect([5, 12, 30].map((i) => ChannelHealth.speed(all[i])), [3, 0, 2]);
  });

  test('a favourite stays in the list when the check got no answer, after the ones that play', () {
    final up = ch('Up One', 'http://a/up.m3u8'), dead = ch('BTV', 'http://b/btv.m3u8'), other = ch('Off Air', 'http://b/off.m3u8');
    ChannelHealth.mark(up, 100);
    ChannelHealth.mark(dead, null);
    ChannelHealth.mark(other, null, silent: true);
    expect(Engine.listedChannels([dead, other, up]).map((c) => c.name), ['Up One']);
    expect(Engine.listedChannels([dead, other, up], favs: {liveKey(dead)}).map((c) => c.name), ['Up One', 'BTV']);
  });
}
