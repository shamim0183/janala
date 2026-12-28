import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/problem_book.dart';
import 'package:janala_next/engine/problems.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Mem {
  String? v;
  String day = '2026-12-24';
  int now = 1000;
  ProblemBook open() => ProblemBook(saved: v, write: (x) => v = x, ver: '0.5.79', today: () => day, now: () => now);
}

void main() {
  test('never keeps links, IPs, titles, mails or Bangla text', () {
    final s = cleanProblemText('GET http://172.16.50.4/Movies/Inception.2010.mkv failed for "The Dark Knight" at 10.1.2.3:8080 a@b.com হাওয়া Up.2009.mp4');
    for (final bad in ['172', 'Inception', 'Dark', '10.1', 'a@b', 'হা', 'Up.2009']) {
      expect(s, isNot(contains(bad)));
    }
    expect(cleanProblemText('FormatException: Unexpected character\n<html>Secret Movie</html>'), 'FormatException: Unexpected character');
  });

  test('a stack keeps code positions only', () {
    expect(cleanStack('Bad state: "Secret"\n#1      _Home.build (package:janala_next/ui/home.dart:12:3)\nhttp://10.0.0.1/Movie Name.mkv'), '#1 _Home.build (package:janala_next/ui/home.dart:12:3)');
  });

  test('no internet is not a problem of the app', () {
    expect(isNoise('_ClientSocketException', 'ClientException with SocketException: Failed host lookup'), true);
    expect(isNoise('TimeoutException', 'TimeoutException after 0:00:08'), true);
    expect(isNoise('RangeError', 'RangeError (index): Invalid value'), false);
  });

  test('switch: a no to statistics is a no here too, unless switched on by hand', () {
    expect(problemsOn(null, null, '2026-12-23', '2026-12-23'), false);
    expect(problemsOn(null, null, '2026-12-23', '2026-12-24'), true);
    expect(problemsOn(null, false, '2026-12-23', '2026-12-24'), false);
    expect(problemsOn(false, true, '2026-12-23', '2026-12-24'), false);
    expect(problemsOn(true, false, null, '2026-12-24'), true);
  });

  test('the same problem is one entry a day, and comes back the next day with its count', () {
    final m = _Mem();
    final b = m.open()..step('open home');
    for (var i = 0; i < 3; i++) {
      b.add('error', place: 'home', detail: 'x is null $i');
    }
    final d = b.due();
    expect(d.length, 1);
    expect((d[0].n, d[0].first, d[0].steps.join(), d[0].ver), (3, true, 'open home', '0.5.79'));
    b
      ..sending()
      ..sent(d, 1)
      ..add('error', place: 'home', detail: 'x is null 9');
    m.now += 5 * 3600000;
    expect(b.due(), isEmpty); // same day: only counted
    m.day = '2026-12-25';
    final again = m.open()..add('error', place: 'home', detail: 'x is null 4'); // after a restart
    expect((again.due()[0].n, again.due()[0].first), (2, false));
  });

  test('at most two requests a day, and waits when the server is not there', () {
    final m = _Mem();
    final b = m.open()..add('crash', place: 'home', detail: 'a');
    b
      ..sending()
      ..later(24);
    expect(b.due(), isEmpty);
    m.now += 25 * 3600000;
    expect(b.due().length, 1);
    b.sending();
    expect(b.due(), isEmpty);
    m.day = '2026-12-25';
    expect(b.due().length, 1);
  });

  test('a flood and a broken save do no harm; steps keep the last 20', () {
    final m = _Mem();
    final b = m.open();
    for (var i = 0; i < 50; i++) {
      b.add('error', place: 'home', detail: 'e${'a' * i}');
      b.step(i.isEven ? 'open home' : 'open live');
    }
    expect((jsonDecode(m.v!) as Map)['q'].length, 8);
    expect(b.steps.length, 20);
    m.v = '{broken';
    expect(m.open().due(), isEmpty);
  });

  testWidgets('a button that does nothing is noticed, one that reacts is not', (tester) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'problem-steps': <String>[]});
    final old = FlutterError.onError;
    Problems.start();
    FlutterError.onError = old;
    await tester.pump(const Duration(milliseconds: 100));
    var n = 0;
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [ProblemRoutes()],
      builder: (_, child) => Listener(behavior: HitTestBehavior.translucent, onPointerDown: Problems.pointerDown, onPointerUp: Problems.pointerUp, child: child),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, set) => Column(children: [
            InkWell(onTap: () => set(() => n++), child: SizedBox(width: 200, height: 80, child: Text('Inception $n'))),
            InkWell(onTap: () {}, child: const SizedBox(width: 200, height: 80, child: Icon(Icons.play_arrow))),
          ]),
        ),
      ),
    ));
    Future<List> saved() async => (jsonDecode((await SharedPreferences.getInstance()).getString('problems') ?? '{"q":[]}') as Map)['q'] as List;
    for (var i = 0; i < 5; i++) {
      await tester.tapAt(const Offset(60, 40));
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(n, 5);
    expect(await saved(), isEmpty);
    for (var i = 0; i < 5; i++) {
      await tester.tapAt(const Offset(60, 120));
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(const Duration(seconds: 2));
    final q = await saved();
    expect(q.length, 1);
    expect(q[0]['kind'], 'button');
    expect(q[0]['detail'], startsWith('no reaction: tap icon '));
    expect(jsonEncode(q), isNot(contains('Inception')));
    // the switch throws away what was collected
    Problems.setEnabled(false);
    expect(await saved(), isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
    Problems.stopForTest();
  });
}
