import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/features/live_tv/presentation/widgets/inline_live_player.dart';
import 'package:janala_next/features/sync/presentation/widgets/sync_widgets.dart';
import 'package:janala_next/ui/app.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Live TV's small player: ✕, sound and full screen go away after 5 seconds, one tap brings them back.
void main() {
  final lib = Platform.environment['JANALA_MPV'];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Engine.prefs = await SharedPreferences.getInstance();
  });

  testWidgets('the buttons hide after 5 s, a tap where ✕ was only shows them again', (tester) async {
    MediaKit.ensureInitialized(libmpv: lib!);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('com.alexmercerind/media_kit_video'), (_) async => null);
    AppState.tab.value = 3;
    var closed = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: InlineLivePlayer(channel: Channel(id: 'x', serverId: 's', name: 'X', url: 'http://127.0.0.1:9/x.m3u8'), onFullScreen: () {}, onClose: () => closed++),
      ),
    ));
    final close = find.byIcon(Icons.close_rounded);
    double shown() => tester.widget<AnimatedOpacity>(find.ancestor(of: close, matching: find.byType(AnimatedOpacity)).first).opacity;
    expect(shown(), 1);
    await tester.pump(const Duration(milliseconds: 4900));
    expect(shown(), 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown(), 0);
    final at = tester.getCenter(close);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 400));
    expect((shown(), closed), (1, 0));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 400));
    expect(closed, 1);
    await tester.pump(const Duration(seconds: 6));
    expect(shown(), 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }, skip: lib == null);

  test('feedback stops at 500 UTF-16 units and keeps whole Bangla letters', () {
    final f = CodeUnitLimit(500);
    final long = TextEditingValue(text: 'ক্ষি' * 200);
    final cut = f.formatEditUpdate(TextEditingValue.empty, long).text;
    expect(cut.length, lessThanOrEqualTo(500));
    expect(cut.length % 'ক্ষি'.length, 0);
    const ok = TextEditingValue(text: 'ভালো');
    expect(f.formatEditUpdate(TextEditingValue.empty, ok), ok);
  });
}
