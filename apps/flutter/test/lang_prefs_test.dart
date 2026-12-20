import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/playback/domain/lang_prefs.dart';

void main() {
  test('normLang: tags, codes and titles (same cases as Normal Janala)', () {
    expect(normLang('bn'), 'ben');
    expect(normLang('ben'), 'ben');
    expect(normLang(null, 'Bangla [ben]'), 'ben');
    expect(normLang('', 'বাংলা'), 'ben');
    expect(normLang('en-US'), 'eng');
    expect(normLang(null, 'Hindi (AAC 5.1)'), 'hin');
    expect(normLang('und', 'Track 2 - english'), 'eng');
    expect(normLang('chi'), 'zho');
    expect(normLang('fre'), 'fra');
    expect(normLang('pt_BR'), 'por');
    expect(normLang('und'), '');
    expect(normLang(null, 'Audio 1'), '');
    expect(normLang(null, 'it is stereo'), '');
  });

  const t = [LangTrack('a1', 'hin', 'Hindi'), LangTrack('a2', 'eng', 'English'), LangTrack('a3', 'tam', 'Tamil')];

  test('chooseTrack', () {
    expect(chooseTrack(t, [], [], 'a1'), isNull);
    expect(chooseTrack(t, ['kor', 'eng', 'hin'], [], 'a1'), 'a2');
    expect(chooseTrack(t, ['hin'], [], 'a1'), isNull);
    expect(chooseTrack(t, ['kor'], ['hin'], 'a1'), 'a2');
    expect(chooseTrack(t, [], ['hin', 'eng'], 'a1'), 'a3');
    expect(chooseTrack(t, ['hin', 'tam'], ['hin'], 'a2'), 'a3');
    expect(chooseTrack(t, [], ['hin', 'eng', 'tam'], 'a1'), isNull);
    expect(chooseTrack(t, [], ['hin'], null), isNull);
    expect(chooseTrack(t, ['eng'], [], null), 'a2');
    expect(chooseTrack(const [], ['eng'], [], null), isNull);
  });

  test('subBlocked', () {
    expect(subBlocked(const LangTrack('s', 'kor', null), ['kor']), isTrue);
    expect(subBlocked(const LangTrack('s', 'eng', null), ['kor']), isFalse);
    expect(subBlocked(null, ['kor']), isFalse);
  });

  test('order helpers and mpv lists', () {
    expect(moveLang(['ben', 'eng', 'hin'], 'hin', -1), ['ben', 'hin', 'eng']);
    expect(moveLang(['ben', 'eng'], 'ben', -1), ['ben', 'eng']);
    expect(cleanOrder(['eng', 'eng', 'xx', 'hin'], ['hin']), ['eng']);
    expect(cleanOrder(null), isEmpty);
    expect(mpvLangList(['eng', 'zho']), 'eng,en,zho,zh,chi');
    expect(mpvLangList([]), '');
  });
}
