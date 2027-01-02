// Settings → "Add a server / M3U": what the test calls "working" can also be added, and nothing else is.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:janala_next/core/detect.dart';
import 'package:janala_next/core/http.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/engine/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const list = '#EXTM3U\n#EXTINF:-1 tvg-logo="",এনটিভি\nhttp://10.0.0.5/ntv.m3u8\n#EXTINF:-1,T Sports\nhttp://10.0.0.5/ts.m3u8\n';
String en(String e, String b) => e;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final asked = <String>[], sent = <Uri>[];

  // the servers of this test; some playlists answer TV players only, as at some ISPs
  final net = MockClient((q) async {
    final u = q.url;
    if (u.host != '10.0.0.5') {
      sent.add(u); // a list the viewer chose to share
      return http.Response('{}', 200);
    }
    asked.add('$u');
    final player = (q.headers['user-agent'] ?? q.headers['User-Agent'] ?? '').startsWith('VLC');
    final (code, body) = switch (u.path) {
      '/tv.m3u' || '/list' => player ? (200, list) : (403, 'no'),
      '/bom.m3u' => (200, '\uFEFF\n# my list\n$list'),
      '/bare.m3u' => (200, list.replaceFirst('#EXTM3U\n', '')),
      '/quick.m3u' => (200, '#EXTM3U\n#EXTINF:-1,Quick TV\nhttp://10.0.0.6/q.m3u8\n'),
      '/slow.m3u' => await Future.delayed(const Duration(seconds: 1), () => (200, '#EXTM3U\n#EXTINF:-1,Slow TV\nhttp://10.0.0.6/s.m3u8\n')),
      '/one.m3u8' => (200, '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\n1.ts\n'),
      '/files/' => (200, '<html><title>Index of /files/</title></html>'),
      '/closed/' => (403, '<html><title>Index of /closed/</title></html>'),
      '/news' => (200, '<html><title>Daily news</title></html>'),
      _ => (404, ''),
    };
    return http.Response.bytes(utf8.encode(body), code, request: q);
  });

  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('janala');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    // the app keeps the first connection it makes: this one
    await http.runWithClient(() => defaultHttp(const HttpReq('http://10.0.0.5/')), () => net);
  });

  for (final path in ['tv.m3u', 'list', 'bom.m3u', 'bare.m3u']) {
    test('a playlist ($path) that works can be added, without asking the server again', () async {
      asked.clear();
      final r = await Engine.testServerUrl('http://10.0.0.5/$path', t: en);
      expect(r.ok, isTrue, reason: r.error);
      expect(r.channelCount, 2);
      expect(r.sampleChannels.first, 'এনটিভি');
      expect(r.server?.kind, 'm3u');
      expect(r.server?.url, 'http://10.0.0.5/$path');
      expect(asked, hasLength(1));
    });
  }

  test('a movie server works, also behind a 403 front page (#5)', () async {
    for (final p in ['files', 'closed']) {
      final r = await Engine.testServerUrl('10.0.0.5/$p/', t: en);
      expect((r.ok, r.server?.kind), (true, 'autoindex'));
    }
  });

  test('an ordinary website opens but does not "work"', () async {
    final r = await Engine.testServerUrl('http://10.0.0.5/news', t: en);
    expect((r.ok, r.statusCode, r.server), (false, 200, null));
    expect(r.error, contains('The site opens'));
  });

  test('one channel is not a playlist; a missing page and a forbidden address do not work', () async {
    expect((await Engine.testServerUrl('http://10.0.0.5/one.m3u8', t: en)).isSingleStream, isTrue);
    expect((await Engine.testServerUrl('http://10.0.0.5/gone', t: en)).ok, isFalse);
    expect((await Engine.testServerUrl('http://127.0.0.1/tv.m3u', t: en)).ok, isFalse);
  });

  test('detection reads a playlist that answers only TV players', () async {
    expect((await detectServer(const Ctx(), 'http://10.0.0.5/tv.m3u'))?.kind, 'm3u');
  });

  test('a list added while the others are being read shows at once and stays', () async {
    SharedPreferences.setMockInitialValues({'servers-at': DateTime.now().millisecondsSinceEpoch});
    Engine.prefs = await SharedPreferences.getInstance();
    await Store.init();
    ServerEntry sv(String path) => ServerEntry(id: path, url: 'http://10.0.0.5/$path', kind: 'm3u', name: path, source: 'directory')..reachable = true;
    Engine.servers.value = [sv('quick.m3u'), sv('slow.m3u')];
    final r = await Engine.testServerUrl('http://10.0.0.5/tv.m3u', t: en);

    Set<String> shown() => {for (final c in Engine.channels.value) c.name};
    final round = Engine.refreshChannels();
    expect(await http.runWithClient(() => Engine.addServer('http://10.0.0.5/tv.m3u', t: en, tested: r.server), () => net), isNull);
    expect(shown(), contains('T Sports'), reason: 'at once, before the slow server answers');
    expect(shown(), isNot(contains('Slow TV')));
    // the address leaves the device only after the viewer's yes
    await pumpEventQueue();
    expect(sent, isEmpty);
    final ask = Engine.askToShare();
    expect(ask?.url, 'http://10.0.0.5/tv.m3u');
    await http.runWithClient(() => Engine.sharePlaylist(ask!), () => net);
    await pumpEventQueue();
    expect(sent.single.path, '/v1/servers');
    expect(Engine.askToShare(), isNull);
    await round;
    expect(shown(), containsAll(['T Sports', 'Quick TV', 'Slow TV']));
  });
}
