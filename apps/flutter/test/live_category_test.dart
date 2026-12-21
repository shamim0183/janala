import 'package:flutter_test/flutter_test.dart';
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
  test('channel quality from the name', () {
    expect(channelQuality('Boishakhi TV (1080p)'), 3);
    expect(channelQuality('T Sports FHD'), 3);
    expect(channelQuality('Star Jalsha HD'), 2);
    expect(channelQuality('Somoy TV'), 2);
    expect(channelQuality('ATN Bangla (480p)'), 1);
    expect(channelQuality('Sony 4K'), 4);
  });
}
