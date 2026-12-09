import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/features/live_tv/domain/isp_channel_probe.dart';
import 'package:janala_next/ui/football.dart';

void main() {
  test('isLocalIspChannelUrl identifies local ISP / BDIX IPv4 hosts over public domains', () {
    expect(isLocalIspChannelUrl('http://10.16.100.244:8080/live/tsports.m3u8'), isTrue);
    expect(isLocalIspChannelUrl('http://103.112.53.10/hls/star.m3u8'), isTrue);
    expect(isLocalIspChannelUrl('http://iptv.dhakaflix.com.bd/stream.m3u8'), isTrue);
    expect(isLocalIspChannelUrl('https://dead-global-iptv.example.com/tsports.m3u8'), isFalse);
  });

  test('pickMatchCandidates ranks user ISP local sports channel ahead of external playlists', () {
    const match = FbMatch(
      id: 'c1',
      league: 'New Zealand in Australia',
      code: 'cricket',
      home: 'AUS',
      away: 'NZ',
      homeLogo: '',
      awayLogo: '',
      homeScore: '294/6',
      awayScore: '',
      state: 'in',
      clock: 'LIVE',
      start: '',
    );

    final channels = [
      Channel(id: 'ext1', serverId: 's1', name: 'T Sports HD', url: 'https://global.example.org/tsports.m3u8', category: 'Sports'),
      Channel(id: 'isp1', serverId: 's2', name: 'T-Sports HD', url: 'http://10.16.100.244:8080/tsports.m3u8', category: 'Sports'),
      Channel(id: 'isp2', serverId: 's2', name: 'Star Sports 1 HD', url: 'http://103.112.53.10/star1.m3u8', category: 'Sports'),
      Channel(id: 'news', serverId: 's2', name: 'Somoy TV', url: 'http://10.16.100.244:8080/somoy.m3u8', category: 'News'),
    ];

    final ranked = pickMatchCandidates(match, channels);
    expect(ranked.map((c) => c.id).toList(), ['isp2', 'isp1', 'ext1']);
  });
}
