import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/features/live_tv/domain/isp_channel_probe.dart';

void main() {
  test('foreign "RTV …" iptv-org channels are not Bangla', () {
    for (final n in ['RTV Nuble (1080p)', 'RTV Noord Extra (1080p)', 'RTV Vida (1080p) [Not 24/7]']) {
      expect(cleanLiveCategory('Bangla', n), 'Other', reason: n);
    }
  });
  test('real Bangla channels stay Bangla', () {
    for (final n in ['RTV (720p)', 'Boishakhi TV (1080p)', 'Channel i HD (720p)', 'Zee Bangla (1080p)', 'Somoy TV', 'RTV Nuble', 'Ekattor TV (720p)']) {
      expect(cleanLiveCategory('Bangla', n), 'Bangla', reason: n);
    }
    expect(cleanLiveCategory('News', 'RTV Nuble (1080p)'), 'News');
  });
  test('Bangla channels and Bangla news, wherever the playlist puts them (same cases as Normal Janala)', () {
    for (final (cat, name, clean, bangla) in [
      ('Bangla', 'RTV (Austria) (1080p)', 'Other', false),
      ('Bangla', 'NTV (Turkiye)', 'Other', false),
      ('Bangla', 'ATN Bangla UK', 'Bangla', true),
      ('News', 'Somoy TV (1080p)', 'News', true),
      ('News', 'Jamuna TV', 'News', true),
      ('News', 'NTV (1080p)', 'News', false),
      ('Entertainment', 'NTV HD', 'Entertainment', true),
      ('News', 'BBC News (1080p)', 'News', false),
      ('Sports', 'T Sports HD', 'Sports', true),
      ('Bangla', 'RTV (720p)', 'Bangla', true),
    ]) {
      expect(cleanLiveCategory(cat, name), clean, reason: name);
      expect(isBanglaChannel(cat, name), bangla, reason: name);
    }
  });
  test('order: Bangla first, then 4K, Full HD, HD, SD; otherwise unchanged', () {
    Channel c(String cat, String n) => Channel(id: n, serverId: 's', name: n, category: cat, url: n);
    final l = liveOrder([c('English', 'Sony 4K'), c('News', 'BBC (1080p)'), c('Bangla', 'ATN Bangla (480p)'), c('News', 'Somoy TV (1080p)'), c('Bangla', 'Channel i HD'), c('Bangla', 'BTV 4K')]);
    expect(l.map((x) => x.name), ['BTV 4K', 'Somoy TV (1080p)', 'Channel i HD', 'ATN Bangla (480p)', 'Sony 4K', 'BBC (1080p)']);
  });
  test('channel quality from the name', () {
    expect(channelQuality('Boishakhi TV (1080p)'), 3);
    expect(channelQuality('T Sports FHD'), 3);
    expect(channelQuality('Star Jalsha HD'), 2);
    expect(channelQuality('Somoy TV'), 2);
    expect(channelQuality('ATN Bangla (480p)'), 1);
    expect(channelQuality('Sony 4K'), 4);
  });
}
