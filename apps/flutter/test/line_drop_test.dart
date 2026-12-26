// A lost line must never hide a channel (same checks as packages/core/test/lineDrop.test.ts).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:janala_next/core/catalog.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/channel_health.dart';
import 'package:janala_next/engine/people.dart';
import 'package:janala_next/engine/store.dart';

List<Channel> list(String net, int hosts, int per) =>
    [for (var i = 0; i < hosts * per; i++) Channel(id: '$net$i', serverId: 's', name: '$net$i', url: 'http://$net${i % hosts}.x/$i.m3u8')];
const Probed silent = (ms: null, answered: false);
const Probed off = (ms: null, answered: true);
const Probed quick = (ms: 50, answered: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  var asn = 100;
  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('janala');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    await Store.init();
  });
  tearDownAll(() => dir.deleteSync(recursive: true));
  setUp(() async {
    ChannelHealth.gather = const Duration(milliseconds: 5);
    ChannelHealth.retry = const Duration(milliseconds: 20);
    ChannelHealth.giveUp = const Duration(milliseconds: 200);
    await ChannelHealth.load(++asn);
  });
  Future<void> run(List<Channel> all, Future<Probed> Function(Channel) probe) => ChannelHealth.run(all, probe, workers: 8, onChange: () {});

  for (final lost in [0, 30]) {
    test('the line drops during the check (a lost request takes $lost ms): no channel is lost', () async {
      ChannelHealth.giveUp = const Duration(seconds: 10);
      final all = list('a$lost-', 40, 25);
      final clock = Stopwatch()..start();
      var n = 0, from = 1 << 40;
      bool dead(Channel c) => c.url.contains('-3.x/');
      bool down() => clock.elapsedMilliseconds >= from && clock.elapsedMilliseconds < from + 400;
      await run(all, (c) async {
        if (++n == 200) from = clock.elapsedMilliseconds;
        if (down() || dead(c)) {
          await Future<void>.delayed(Duration(milliseconds: lost));
          return silent;
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
        return down() ? silent : quick;
      });
      expect(all.where((c) => !ChannelHealth.playsHere(c)).every(dead), isTrue);
      expect(all.where(ChannelHealth.playsHere).length, 975);
      expect(ChannelHealth.fullPass, isTrue);
    });
  }

  test('the line stays away: the check stops, saves nothing wrong, and the next one goes on', () async {
    final all = list('b', 40, 25);
    var n = 0;
    await run(all, (_) async => ++n <= 200 ? quick : silent);
    expect(all.where((c) => ChannelHealth.state(c) == false), isEmpty);
    expect(ChannelHealth.fullPass, isFalse);
    await run(all, (_) async => quick);
    expect(all.every(ChannelHealth.playsHere), isTrue);
  });

  test('offline from the start: nothing is saved', () async {
    final all = list('c', 5, 5);
    await run(all, (_) async => silent);
    expect(all.every((c) => ChannelHealth.state(c) == null), isTrue);
    await run(all, (_) async => quick);
    expect(all.every(ChannelHealth.playsHere), isTrue);
  });

  test('channels hidden by mistake before this version come back after the next check', () async {
    final all = list('d', 4, 10);
    await run(all, (c) async => c.url.contains(RegExp('d[01]')) ? quick : off);
    expect(all.where((c) => ChannelHealth.state(c) == false).length, 20);
    final saved = (await Store.read('chhealth-$asn')) as Map;
    await Store.write('chhealth-$asn', {...saved, 'rules': 2}); // as an older version left it
    await ChannelHealth.load(asn);
    expect(ChannelHealth.fullPass, isTrue); // the others stay hidden until they are checked
    await run(all, (c) async => c.url.contains('d3') ? off : quick);
    expect(all.where(ChannelHealth.playsHere).length, 30);
  });

  test('a channel that fails to play is hidden only when the line works', () async {
    final all = list('e', 3, 3);
    await run(all, (_) async => quick);
    expect(await ChannelHealth.failed([all[0]], (_) async => silent, all: all), isFalse);
    expect(ChannelHealth.playsHere(all[0]), isTrue);
    expect(await ChannelHealth.failed([all[0]], (c) async => c == all[0] ? silent : quick, all: all), isTrue);
    expect(ChannelHealth.playsHere(all[0]), isFalse);
  });

  test('many servers at once: the dead ones hold nothing up, and one server never gets more than 8 questions at once', () async {
    final all = list('f', 360, 10);
    final open = <String, int>{};
    var most = 0;
    final w = Stopwatch()..start();
    await ChannelHealth.run(all, (c) async {
      final h = Uri.parse(c.url).host;
      final dead = int.parse(h.substring(1, h.indexOf('.'))) % 6 != 0;
      most = math.max(most, open[h] = (open[h] ?? 0) + 1);
      await Future<void>.delayed(Duration(milliseconds: dead ? 80 : 6)); // 50 times faster than life
      open[h] = open[h]! - 1;
      return dead ? silent : quick;
    }, workers: 24, hosts: 40, onChange: () {});
    expect(all.where(ChannelHealth.playsHere).length, 600);
    expect(most, lessThanOrEqualTo(8));
    expect(w.elapsedMilliseconds, lessThan(6000)); // 8.5 s and more with 8 at once, one after another
  });

  test('actor search asks again after the line was down, and only once when it was answered', () async {
    final cat = [Title(key: 'k', title: 'Film 1', year: 2020, type: 'movie')];
    var up = false, calls = 0, hits = 0;
    final client = MockClient((req) async {
      calls++;
      if (!up) throw const SocketException('down');
      return http.Response(
          jsonEncode(req.url.path.contains('/catalog/')
              ? {'metas': [for (final i in [1, 2, 3]) {'id': 'tt$i', 'name': 'Film $i', 'releaseInfo': '2020'}]}
              : {'meta': {'cast': ['Shakib Khan']}}),
          200);
    });
    Future<void> find() => http.runWithClient(() => findPeople(cat, 'shakib khan', (_) => hits++), () => client);
    await find();
    expect((hits, calls), (0, 2));
    up = true;
    await find();
    expect(hits, 1);
    final asked = calls;
    await find();
    expect((hits, calls), (2, asked));
  });
}
