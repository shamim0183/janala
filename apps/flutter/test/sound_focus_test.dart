// A phone call: only what the call paused goes on after it.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/sound_focus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('net.janala.next/focus');
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final told = <Object?>[];

  Future<void> android(String what) => m.handlePlatformMessage(ch.name, const StandardMethodCodec().encodeMethodCall(MethodCall(what)), (_) {});

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    told.clear();
    m.setMockMethodCallHandler(ch, (c) async => told.add(c.arguments));
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('pauses the one that plays, and that one goes on', () async {
    final did = <String>[];
    final a = StreamController<bool>(sync: true), b = StreamController<bool>(sync: true);
    final offA = SoundFocus.follow(a.stream, play: () => did.add('a plays'), pause: () => did.add('a pauses'));
    final offB = SoundFocus.follow(b.stream, play: () => did.add('b plays'), pause: () => did.add('b pauses'));
    a.add(true);
    a.add(false); // the film underneath
    b.add(true);
    expect(told, [true, false, true]);
    await android('pause');
    b.add(false);
    await android('play');
    expect(did, ['b pauses', 'b plays']);
    b.add(true);

    // the player was closed during the call
    did.clear();
    await android('pause');
    b.add(false);
    offB();
    await android('play');
    expect(did, ['b pauses']);
    offA();
  });

  test('closing a player that plays gives the sound back', () {
    final a = StreamController<bool>(sync: true);
    final off = SoundFocus.follow(a.stream, play: () {}, pause: () {});
    a.add(true);
    off();
    expect(told, [true, false]);
  });

  test('other systems: nothing is sent', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final a = StreamController<bool>(sync: true);
    SoundFocus.follow(a.stream, play: () {}, pause: () {});
    a.add(true);
    expect(told, isEmpty);
  });
}
