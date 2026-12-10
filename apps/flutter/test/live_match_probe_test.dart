import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/features/live_tv/domain/isp_channel_probe.dart';
import 'package:janala_next/features/live_tv/presentation/screens/football_screen.dart';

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

    // ILT20 must NOT falsely pick T-SPORTS-HD (South Asia TV rights are Zee network)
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
    expect(pickMatchCandidates(ilt20, channels), isEmpty);

    // ISPL (CHS vs MAM) maps to T-SPORTS-HD
    const ispl = FbMatch(
      id: 'c4',
      league: 'Indian Street Premier League',
      code: 'cricket',
      home: 'CHS',
      away: 'MAM',
      homeLogo: '',
      awayLogo: '',
      homeScore: '92/3',
      awayScore: '',
      state: 'in',
      clock: 'LIVE',
      start: '',
    );
    expect(pickMatchCandidates(ispl, channels).first.id, 'isp_tsports');
  });

  test('assignExclusiveChannels never assigns the same TV channel to two simultaneous live matches', () {
    const m1 = FbMatch(
      id: 'm1',
      league: 'BPL',
      code: 'cricket',
      home: 'BAN',
      away: 'COM',
      homeLogo: '',
      awayLogo: '',
      homeScore: '120/2',
      awayScore: '',
      state: 'in',
      clock: 'LIVE',
      start: '',
    );
    const m2 = FbMatch(
      id: 'm2',
      league: 'Indian Street Premier League',
      code: 'cricket',
      home: 'CHS',
      away: 'MAM',
      homeLogo: '',
      awayLogo: '',
      homeScore: '88/1',
      awayScore: '',
      state: 'in',
      clock: 'LIVE',
      start: '',
    );
    final tSportsHd = Channel(id: 'ch1', serverId: 's1', name: 'T-SPORTS-HD', url: 'http://172.20.5.50/tsports.m3u8', category: 'Sports');
    final tSportsSd = Channel(id: 'ch2', serverId: 's1', name: 'T Sports SD', url: 'http://172.20.5.50/tsports_sd.m3u8', category: 'Sports');
    final sony2 = Channel(id: 'ch3', serverId: 's1', name: 'SONY-SPORTS-TEN-2', url: 'http://172.20.5.50/sony2.m3u8', category: 'Sports');

    // Both matches want T Sports first; m1 gets T-SPORTS-HD, m2 must NOT also get T Sports SD (same physical channel), so m2 falls back to Sony Ten 2!
    final assigned = assignExclusiveChannels(
      [m1, m2],
      {
        'm1': [tSportsHd, tSportsSd],
        'm2': [tSportsHd, tSportsSd, sony2],
      },
    );
    expect(assigned['m1']?.id, 'ch1');
    expect(assigned['m2']?.id, 'ch3');
  });
}
