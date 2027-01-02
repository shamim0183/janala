// The same checks as packages/core/test/parse.test.ts: the Dart port must read BDIX servers
// exactly like the TypeScript app does.
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/catalog.dart';
import 'package:janala_next/core/connectors.dart';
import 'package:janala_next/core/dirwalk.dart';
import 'package:janala_next/core/net.dart';
import 'package:janala_next/core/parse.dart';
import 'package:janala_next/core/search.dart';
import 'package:janala_next/core/types.dart';

void main() {
  group('parseName (real BDIX names)', () {
    test('movie file with lots of noise', () {
      final p = parseName('Death of a Unicorn (2025) 1080p BluRay x265 HEVC ESub [Dual Audio][Hindi 5.1+English 5.1] -HDHub.mkv');
      expect(p.title, 'Death of a Unicorn');
      expect(p.year, 2025);
      expect(p.quality, '1080p');
      expect(p.tags, containsAll(['Dual Audio', 'HEVC', 'Hindi', 'English']));
      expect(p.isSeries, false);
    });
    test('dotted scene name', () {
      final p = parseName('Dune.Part.Two.2024.1080p.BluRay.x264.mkv');
      expect(p.title, 'Dune Part Two');
      expect(p.year, 2024);
    });
    test('series folder', () {
      final p = parseName('18 Again (TV Series 2020) 720p [Dual Audio]/');
      expect(p.title, '18 Again');
      expect(p.year, 2020);
      expect(p.isSeries, true);
    });
    test('episode file', () {
      final p = parseName('18 Again S01E02  720p AMZN WEBRip x265 HEVC ESub [Dual Audio][Hindi 2.0+Korean 2.0] -MsMod.mkv');
      expect(p.title, '18 Again');
      expect(p.season, 1);
      expect(p.episode, 2);
      expect(p.isSeries, true);
    });
    test('hyphen subtitle', () => expect(parseName('Avatar-Fire and Ash (2025) 1080p [Dual Audio]').title, 'Avatar: Fire and Ash'));
    test('ongoing series year range', () {
      final p = parseName('A Bloody Lucky Day (TV Series 2023– ) 720p [Dual Audio]');
      expect(p.title, 'A Bloody Lucky Day');
      expect(p.year, 2023);
    });
    test('cam rip tagged', () => expect(parseName('Gunmaaster G9 (2026) 1080p CAMRip.mp4').tags, contains('CAM')));
    test('grouping folders', () {
      for (final n in ['(2025) 1080p', '2026', '(1995) 1080p & Before', 'Season 1', 'A']) {
        expect(isGroupingFolder(n), true, reason: n);
      }
      expect(isGroupingFolder('Jailer 2 (2026)'), false);
    });
    test('categories from DhakaFlix paths', () {
      expect(categorize(['DHAKA-FLIX-7 / Kolkata Bangla Movies']), contains('Bangla'));
      expect(categorize(['SOUTH INDIAN MOVIES / Hindi Dubbed']), containsAll(['South Indian', 'Hindi', 'Dual Audio']));
      expect(categorize(['Anime & Cartoon TV Series']), containsAll(['Anime', 'Animation']));
    });
  });

  group('security helpers', () {
    test('strips personal sessions before sharing', () {
      expect(stripSecrets('http://10.16.100.244/dashboard.php?session=3b4e766aee&category=19'), 'http://10.16.100.244/dashboard.php?category=19');
    });
    test('keeps personal playlist links on the device', () {
      for (final u in [
        'http://x.example.com/get.php?username=ali&password=pw1&type=m3u_plus',
        'http://x.example.com/live/ali/pw1/22.m3u8',
        'http://x.example.com/ali/pw1/22',
        'http://x.example.com/playlist/ali/pw1/m3u_plus',
        'http://x.example.com/pl.m3u?u=ali&p=pw1',
        'http://x.example.com/list/8f3c9a77d0e14b/tv.m3u',
        'http://ali:pw1@x.example.com/a.m3u',
        'https://raw.githubusercontent.com/a/b/main/tv.m3u?token=ABC',
        'not a link',
      ]) {
        expect(isPersonalLink(u), true, reason: u);
      }
      for (final u in [
        'http://10.16.100.244/list.m3u',
        'http://tv.example.com/bangla/channels.m3u8',
        'https://raw.githubusercontent.com/a/b/0123456789abcdef0123456789abcdef01234567/tv.m3u',
        'https://iptv-org.github.io/iptv/countries/bd.m3u',
        'http://tv.example.com/list.php?type=m3u',
      ]) {
        expect(isPersonalLink(u), false, reason: u);
      }
    });
    test('blocks dangerous hosts', () {
      for (final h in ['localhost', '127.0.0.1', '169.254.169.254', '0.0.0.0', '::1', 'metadata.google.internal']) {
        expect(isForbiddenHost(h), true, reason: h);
      }
      expect(isAllowedServerUrl('http://172.16.50.4/'), true);
      expect(isAllowedServerUrl('http://cineplexbd.net/'), true);
      expect(isAllowedServerUrl('file:///etc/passwd'), false);
      expect(isAllowedServerUrl('http://user:pw@10.0.0.1/'), false);
      expect(isAllowedServerUrl('http://169.254.169.254/latest/meta-data'), false);
    });
    test('server ids match the TypeScript app', () {
      // same FNV-1a hash as packages/core (checked with node)
      expect(hashId('172.16.50.14'), '1b4q51g');
      expect(serverIdFor('http://172.16.50.14/'), '1b4q51g');
    });
  });

  group('listing parsers', () {
    test('h5ai children only', () {
      final items = [
        {'href': '/', 'time': 1},
        {'href': '/DHAKA-FLIX-14/', 'time': 1},
        {'href': '/DHAKA-FLIX-14/English%20Movies%20%281080p%29/', 'time': 2},
        {'href': '/DHAKA-FLIX-14/English%20Movies%20%281080p%29/%282025%29%201080p/', 'time': 3, 'size': null},
        {'href': '/DHAKA-FLIX-14/English%20Movies%20%281080p%29/%282025%29%201080p/deep/', 'time': 3},
      ];
      final c = h5aiChildren(items, '/DHAKA-FLIX-14/English%20Movies%20%281080p%29/', 'http://172.16.50.14');
      expect(c, hasLength(1));
      expect(c[0].name, '(2025) 1080p');
      expect(c[0].isDir, true);
      expect(c[0].mtime, 3);
    });
    test('apache autoindex with dates and sizes', () {
      const html =
          '<pre><a href="?C=N;O=D">Name</a>\n<a href="../">Parent Directory</a>\n<a href="Blind%20Game%20(2026)/">Blind Game (2026)/</a>   28-Nov-2026 21:15    -\n<a href="x.mkv">x.mkv</a>   2026-11-28 21:15  2.1G\n</pre>';
      final e = parseAutoindex(html, 'http://cdn1.example.net/Movies/Hindi/2026/');
      expect(e, hasLength(2));
      expect(e[0].name, 'Blind Game (2026)');
      expect(e[0].isDir, true);
      expect(e[0].mtime, DateTime.utc(2026, 11, 28, 21, 15).millisecondsSinceEpoch);
      expect(e[1].size, greaterThan(2e9));
    });
    test('m3u playlist', () {
      final ch = parseM3U('#EXTM3U\n#EXTINF:-1 tvg-id="ntv" tvg-logo="http://x/ntv.png" group-title="Bangla",NTV HD\nhttp://10.0.0.5/ntv/index.m3u8\n', 'http://10.0.0.5/', 's');
      expect(ch[0].id, 'ntv');
      expect(ch[0].name, 'NTV HD');
      expect(ch[0].category, 'Bangla');
      expect(ch[0].url, 'http://10.0.0.5/ntv/index.m3u8');
    });
  });

  group('catalog + search', () {
    RawItem item(String s, String title, int year, {int? addedAt, String? quality, String? poster, List<String> cats = const ['Hindi']}) =>
        RawItem(serverId: s, ref: s + title, title: title, year: year, type: 'movie', categories: [...cats], addedAt: addedAt, quality: quality, poster: poster);
    final cat = buildCatalog([
      item('a', 'Jailer 2', 2026, addedAt: 3, quality: '720p'),
      item('b', 'Jailer 2', 2026, addedAt: 5, quality: '1080p', poster: 'p.jpg'),
      item('a', 'Avengers: Endgame', 2019, addedAt: 1, cats: ['English']),
      item('c', 'Dhurandhar The Revenge', 2026, addedAt: 4),
      item('c', 'Pathaan', 2023, addedAt: 2),
    ]);
    test('merges the same title across servers', () {
      final j = cat.firstWhere((t) => t.title == 'Jailer 2');
      expect(j.sources, hasLength(2));
      expect(j.quality, '1080p');
      expect(j.addedAt, 5);
      expect(titleKey('The Jailer 2', 2026, 'movie'), titleKey('jailer-2', 2026, 'movie'));
    });
    test('rows newest first', () {
      final rows = buildRows(cat);
      expect(rows.firstWhere((r) => r.id == 'new-movies').items.first.title, 'Jailer 2');
      expect(rows.firstWhere((r) => r.id == 'hindi').items.map((t) => t.title).toList(), ['Jailer 2', 'Dhurandhar The Revenge', 'Pathaan']);
    });
    test('continue-watching row shows even with one title', () {
      final rows = buildRows(cat, continueKeys: [cat.firstWhere((t) => t.title == 'Pathaan').key]);
      expect(rows.first.id, 'continue');
      expect(rows.first.items.map((t) => t.title).toList(), ['Pathaan']);
    });
    test('search: typos, Bangla speech, years', () {
      expect(search(cat, 'avngers endgam').first.title, 'Avengers: Endgame');
      expect(toLatin('জেইলার'), 'jeilar');
      expect(search(cat, 'জেইলার').first.title, 'Jailer 2');
      expect(search(cat, 'পাঠান').first.title, 'Pathaan');
      expect(search(cat, 'dhurandhar').first.title, 'Dhurandhar The Revenge');
      expect(search(cat, 'जेलर 2').first.title, 'Jailer 2');
      expect(search(cat, 'पठान').first.title, 'Pathaan');
      expect(search(cat, 'धुरंधर').first.title, 'Dhurandhar The Revenge');
      expect(search(cat, '2026').map((t) => t.title).toList(), ['Jailer 2', 'Dhurandhar The Revenge']);
    });
  });

  group('subtitles next to videos', () {
    test('matches .srt files to their video and names the language', () {
      final files = [MediaFile(url: 'http://x/Movie.2024.1080p.mkv', name: 'Movie.2024.1080p.mkv'), MediaFile(url: 'http://x/Movie.2024.720p.mkv', name: 'Movie.2024.720p.mkv')];
      attachSubs(files, const [
        DirEntry(name: 'Movie.2024.1080p.eng.srt', url: 'http://x/Movie.2024.1080p.eng.srt', isDir: false),
        DirEntry(name: 'Movie.2024.1080p.bangla.srt', url: 'http://x/Movie.2024.1080p.bangla.srt', isDir: false),
        DirEntry(name: 'poster.jpg', url: 'http://x/poster.jpg', isDir: false),
      ]);
      expect(files[0].subs.map((s) => s.label).toList(), ['English', 'বাংলা']);
      expect(files[1].subs, isEmpty);
    });
    test('gives a lone video every subtitle in the folder', () {
      final files = [MediaFile(url: 'http://x/a.mkv', name: 'a.mkv')];
      attachSubs(files, const [DirEntry(name: 'English.srt', url: 'http://x/English.srt', isDir: false)]);
      expect(files[0].subs.first.url, 'http://x/English.srt');
    });
  });
}
