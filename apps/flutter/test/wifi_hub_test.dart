import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/wifi_hub.dart';

void main() {
  test('WifiHub serves Safari PWA, Range 206 video proxy, HLS rewrite, and blocks unregistered tokens', () async {
    // 1. Start a tiny local mock BDIX media server
    final bdix = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    const fakeVideo = '0123456789ABCDEFGHIJ';
    const fakeSegment = 'FAKE_TS_SEGMENT_DATA';
    bdix.listen((req) async {
      final res = req.response;
      if (req.uri.path == '/movie.mp4') {
        final range = req.headers.value(HttpHeaders.rangeHeader);
        if (range == 'bytes=2-6') {
          res.statusCode = 206;
          res.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
          res.headers.set(HttpHeaders.contentRangeHeader, 'bytes 2-6/${fakeVideo.length}');
          res.write(fakeVideo.substring(2, 7));
        } else {
          res.statusCode = 200;
          res.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
          res.write(fakeVideo);
        }
        await res.close();
        return;
      }
      if (req.uri.path == '/live/index.m3u8') {
        res.statusCode = 200;
        res.headers.set(HttpHeaders.contentTypeHeader, 'application/vnd.apple.mpegurl');
        res.write('#EXTM3U\n#EXTINF:6.0,\nseg01.ts\n');
        await res.close();
        return;
      }
      if (req.uri.path == '/live/seg01.ts') {
        res.statusCode = 200;
        res.headers.set(HttpHeaders.contentTypeHeader, 'video/mp2t');
        res.write(fakeSegment);
        await res.close();
        return;
      }
      res.statusCode = 404;
      await res.close();
    });

    final ok = await WifiHub.start(port: 0, bindAddress: InternetAddress.loopbackIPv4);
    expect(ok, isTrue);
    final hubBase = 'http://127.0.0.1:${WifiHub.boundPort}';
    final client = HttpClient();

    try {
      // A. Root HTML serves Safari PWA
      final rHome = await (await client.getUrl(Uri.parse('$hubBase/'))).close();
      expect(rHome.statusCode, 200);
      final html = await utf8.decoder.bind(rHome).join();
      expect(html.contains('apple-mobile-web-app-capable'), isTrue);
      expect(html.contains('vlc-x-callback://'), isTrue);

      // B. Range 206 streaming proxy works with registered token
      final vidTok = WifiHub.registerUrlForTest('http://127.0.0.1:${bdix.port}/movie.mp4');
      final rangeReq = await client.getUrl(Uri.parse('$hubBase/stream/$vidTok'));
      rangeReq.headers.set(HttpHeaders.rangeHeader, 'bytes=2-6');
      final rStream = await rangeReq.close();
      expect(rStream.statusCode, 206);
      expect(rStream.headers.value(HttpHeaders.contentRangeHeader), 'bytes 2-6/20');
      expect(await utf8.decoder.bind(rStream).join(), '23456');

      // C. HLS manifest rewrites relative .ts into /stream/<subToken> and streams it
      final hlsTok = WifiHub.registerUrlForTest('http://127.0.0.1:${bdix.port}/live/index.m3u8');
      final rHls = await (await client.getUrl(Uri.parse('$hubBase/hls/$hlsTok'))).close();
      expect(rHls.statusCode, 200);
      final m3u8 = await utf8.decoder.bind(rHls).join();
      final segLine = const LineSplitter().convert(m3u8).firstWhere((l) => l.startsWith('/stream/'));
      final rSeg = await (await client.getUrl(Uri.parse('$hubBase$segLine'))).close();
      expect(rSeg.statusCode, 200);
      expect(await utf8.decoder.bind(rSeg).join(), fakeSegment);

      // D. Unregistered arbitrary token returns 404 (SSRF protection)
      final rBad = await (await client.getUrl(Uri.parse('$hubBase/stream/doesnotexist99'))).close();
      expect(rBad.statusCode, 404);
      await rBad.drain<void>();
    } finally {
      client.close(force: true);
      await WifiHub.stop();
      await bdix.close(force: true);
    }
  });
}
