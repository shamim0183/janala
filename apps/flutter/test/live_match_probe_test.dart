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
      Channel(id: 'isp_gazi', serverId: 's2', name: 'GAZI TV HD', url: 'http://10.16.100.244:8080/gtv.m3u8', category: 'Sports'),
      Channel(id: 'isp_tsports', serverId: 's2', name: 'T-SPORTS-HD', url: 'http://10.16.100.244:8080/tsports.m3u8', category: 'Sports'),
      Channel(id: 'isp_star1', serverId: 's2', name: 'STAR-SPORTS-1-HD', url: 'http://103.112.53.10/star1.m3u8', category: 'Sports'),
      Channel(id: 'isp_sony5', serverId: 's2', name: 'SONY-SPORTS-TEN-5', url: 'http://103.112.53.10/sony5.m3u8', category: 'Sports'),
      Channel(id: 'news', serverId: 's2', name: 'Somoy TV', url: 'http://10.16.100.244:8080/somoy.m3u8', category: 'News'),
    ];

    // AUS vs NZ picks Star Sports 1 HD first (not Gazi TV!)
    final ausRanked = pickMatchCandidates(match, channels);
    expect(ausRanked.first.id, 'isp_star1');

    // England in South Africa picks Sony Sports Ten 5 first (hyphenated name normalized!)
    const engSa = FbMatch(
      id: 'c2',
      league: 'England in South Africa',
      code: 'cricket',
      home: 'SA-XI',
      away: 'ENG',
      homeLogo: '',
      awayLogo: '',
      homeScore: '52',
      awayScore: '232/6',
      state: 'in',
      clock: 'LIVE',
      start: '',
    );
    expect(pickMatchCandidates(engSa, channels).first.id, 'isp_sony5');

    // ILT20 picks T-SPORTS-HD first (hyphenated name normalized!)
    const ilt20 = FbMatch(
      id: 'c3',
      league: 'ILT20',
      code: 'cricket',
      home: 'SW',
      away: 'ADKR',
      homeLogo: '',
      awayLogo: '',
      homeScore: '147/3',
      awayScore: '',
      state: 'in',
      clock: 'LIVE',
      start: '',
    );
    expect(pickMatchCandidates(ilt20, channels).first.id, 'isp_tsports');
  });
}
