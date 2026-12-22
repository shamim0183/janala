// Same checks as packages/core/test/people.test.ts (#148).
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/catalog.dart';
import 'package:janala_next/core/parse.dart';
import 'package:janala_next/core/people.dart';
import 'package:janala_next/core/types.dart';

Title _t(String title, int year, {Meta? meta}) => Title(key: '$title|$year', title: title, year: year, type: 'movie')..meta = meta;
List<String> _names(List<Title> l) => [for (final t in l) t.title];

void main() {
  final cat = [
    _t('Jawan', 2023, meta: const Meta(cast: ['Shah Rukh Khan', 'Nayanthara'], director: ['Atlee'])),
    _t('Pathaan', 2023),
    _t('Don', 2006),
    _t('Don', 1978),
    _t('Inception', 2010, meta: const Meta(imdbId: 'tt1375666', director: ['Christopher Nolan'])),
    _t('Khan Brothers', 2001),
  ];
  test('a person by full name, part of it, Bangla or another spelling', () {
    for (final q in ['Shah Rukh Khan', 'shah rukh', 'Shahrukh Khan', 'শাহরুখ খান']) {
      expect(isPerson(q, 'Shah Rukh Khan'), true, reason: q);
    }
    for (final q in ['Salman Khan', 'sha', 'avatar', 'an']) {
      expect(isPerson(q, 'Shah Rukh Khan'), false, reason: q);
    }
  });
  test('titles by known cast and director', () {
    expect(_names(peopleInCatalog(cat, 'shahrukh khan').titles), ['Jawan']);
    final n = peopleInCatalog(cat, 'nolan');
    expect((n.name, _names(n.titles).single), ('Christopher Nolan', 'Inception'));
  });
  test('a filmography by name + year or IMDb id, never another film of the same name', () {
    final got = worksInCatalog(cat, const [Work('Pathaan', year: 2023), Work('Don', year: 2006), Work('X', imdbId: 'tt1375666')]);
    expect([for (final t in got) '${t.title} ${t.year}'], ['Pathaan 2023', 'Don 2006', 'Inception 2010']);
  });
  test('sure it is a person first', () {
    expect(confirmPerson('shahrukh khan', [['Shah Rukh Khan', 'Atlee'], ['Shah Rukh Khan'], ['Kajol'], ['Shah Rukh Khan']]), 'Shah Rukh Khan');
    expect(confirmPerson('khan', [['William Shatner'], ['Marlon Brando'], ['Aamir Khan'], ['Tom Hanks']]), null);
    expect(confirmPerson('avatar', []), null);
    expect([for (final w in worksToCheck('khan', const [Work('My Name Is Khan', imdbId: 'a'), Work('Jawan', imdbId: 'b')])) w.title], ['Jawan']);
    expect(respell('shahrukh khan', const [Work('Kuch'), Work('Up Close and Personal with Shah Rukh Khan')]), 'shah rukh khan');
  });
  test('titles named like the query stay on top, no repeats', () {
    expect(_names(mergePeople('khan', [cat[0], cat[5]], [cat[1], cat[0]])), ['Khan Brothers', 'Pathaan', 'Jawan']);
  });
  test('CAM names, not films called Cam or Camp', () {
    for (final n in ['Movie.2026.1080p.HDCAM.x264.mkv', 'Movie 2026 HQ-CAM', 'Movie_2026_HDTS_', 'A 720p Hindi CAM', 'x%5BHDCAM%5D.mkv', 'Movie HDTC', 'Movie CAMRip']) {
      expect(isCamName(n), true, reason: n);
    }
    for (final n in ['Cam (2018) 1080p WEB-DL.mkv', 'Camp Rock 720p', 'Scam 1992 1080p', 'Movie 1080p BluRay', 'Campus 100%.mkv', 'Movie DTS-HD 1080p']) {
      expect(isCamName(n), false, reason: n);
    }
    expect(withoutCam([MediaFile(url: 'http://a/X.HDCAM.mkv', name: 'X'), MediaFile(url: 'http://a/X.1080p.mkv', name: 'X')]).length, 1);
  });
}
