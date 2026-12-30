import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/live_presence.dart';

void main() {
  test('LivePresence.cleanText strips URLs, credentials and whitespace', () {
    expect(LivePresence.cleanText('https://user:pass@iptv.example.com/a.m3u8', 90), '');
    expect(LivePresence.cleanText('T Sports token=secret123', 90), '');
    expect(LivePresence.cleanText('  Interstellar \n (2014)  ', 90), 'Interstellar (2014)');
    expect(LivePresence.cleanText('1234567890', 5), '12345');
  });

  test('LivePresence.episodeSub formats season/episode badges', () {
    expect(LivePresence.episodeSub(null, null), '');
    expect(LivePresence.episodeSub(1, 2), 'S01E02');
    expect(LivePresence.episodeSub(12, 5), 'S12E05');
    expect(LivePresence.episodeSub(null, 3), 'E03');
  });
}
