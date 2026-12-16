// Instant / progressive catalog: bursts of scan results are coalesced into few UI rebuilds,
// and a user's own M3U playlist shows first on their device.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/coalesce.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/engine.dart';

void main() {
  group('Coalescer', () {
    test('a burst of 1000 pokes runs the action only a couple of times', () async {
      var runs = 0;
      final c = Coalescer(() => runs++, gap: () => const Duration(milliseconds: 80));
      for (var i = 0; i < 1000; i++) {
        c.poke();
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(runs, 1, reason: 'first poke after a quiet spell runs on the next tick');
      for (var i = 0; i < 1000; i++) {
        c.poke();
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(runs, 2, reason: 'pokes inside the gap fold into one trailing run');
      expect(c.pending, isFalse);
    });

    test('pokes during a slow run are folded into exactly one more run', () async {
      var runs = 0;
      var active = 0, maxActive = 0;
      final c = Coalescer(() async {
        runs++;
        active++;
        if (active > maxActive) maxActive = active;
        await Future<void>.delayed(const Duration(milliseconds: 60));
        active--;
      }, gap: () => Duration.zero);
      c.poke();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      for (var i = 0; i < 50; i++) {
        c.poke();
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(runs, 2);
      expect(maxActive, 1, reason: 'never two merges at once');
    });

    test('a failing action does not stop later runs', () async {
      var runs = 0;
      final c = Coalescer(() {
        runs++;
        throw StateError('boom');
      }, gap: () => Duration.zero);
      c.poke();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      c.poke();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(runs, 2);
    });
  });

  group('mergeOwnChannels', () {
    Channel ch(String server, String name) => Channel(id: '$server-$name', serverId: server, name: name, url: 'http://x/$name');

    test('own playlist goes first and wins same-named channels', () {
      final existing = [ch('a', 'Somoy TV'), ch('a', 'Channel i'), ch('mine', 'Old')];
      final out = mergeOwnChannels([ch('mine', 'Somoy TV HD'), ch('mine', 'Duronto')], existing, 'mine');
      expect(out.map((c) => '${c.serverId}:${c.name}').toList(), ['mine:Somoy TV HD', 'mine:Duronto', 'a:Channel i']);
    });

    test('empty existing list', () {
      expect(mergeOwnChannels([ch('m', 'A')], const [], 'm').length, 1);
    });
  });
}
