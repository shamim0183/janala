/// Audio / subtitle language order and blocked languages (#16). Same rules as Normal Janala
/// (`packages/core/src/langPrefs.ts`, `MyLang.java`): the first track in the viewer's order wins; no
/// match → the player's own pick stays, unless its language is blocked → the first track that isn't;
/// an empty order changes nothing.
library;

class LangInfo {
  final String code, en, bn;
  final List<String> alias;
  const LangInfo(this.code, this.en, this.bn, this.alias);
}

/// the languages offered in Settings (same codes and order as Normal Janala)
const kLangs = <LangInfo>[
  LangInfo('ben', 'Bangla', 'বাংলা', ['bn', 'bengali', 'bangla', 'বাংলা']),
  LangInfo('eng', 'English', 'ইংরেজি', ['en', 'english']),
  LangInfo('hin', 'Hindi', 'হিন্দি', ['hi', 'hindi', 'हिन्दी', 'हिंदी']),
  LangInfo('tam', 'Tamil', 'তামিল', ['ta', 'tamil']),
  LangInfo('tel', 'Telugu', 'তেলুগু', ['te', 'telugu']),
  LangInfo('mal', 'Malayalam', 'মালায়ালম', ['ml', 'malayalam']),
  LangInfo('kan', 'Kannada', 'কন্নড়', ['kn', 'kannada']),
  LangInfo('urd', 'Urdu', 'উর্দু', ['ur', 'urdu']),
  LangInfo('jpn', 'Japanese', 'জাপানি', ['ja', 'jp', 'japanese']),
  LangInfo('kor', 'Korean', 'কোরিয়ান', ['ko', 'korean']),
  LangInfo('zho', 'Chinese', 'চাইনিজ', ['zh', 'chi', 'chinese', 'mandarin', 'cantonese']),
  LangInfo('spa', 'Spanish', 'স্প্যানিশ', ['es', 'spanish', 'español', 'castellano', 'latino']),
  LangInfo('fra', 'French', 'ফরাসি', ['fr', 'fre', 'french', 'français']),
  LangInfo('ara', 'Arabic', 'আরবি', ['ar', 'arabic']),
  LangInfo('tur', 'Turkish', 'তুর্কি', ['tr', 'turkish']),
  LangInfo('rus', 'Russian', 'রুশ', ['ru', 'russian']),
  LangInfo('deu', 'German', 'জার্মান', ['de', 'ger', 'german', 'deutsch']),
  LangInfo('ita', 'Italian', 'ইতালিয়ান', ['it', 'italian']),
  LangInfo('por', 'Portuguese', 'পর্তুগিজ', ['pt', 'portuguese']),
  LangInfo('ind', 'Indonesian', 'ইন্দোনেশিয়ান', ['id', 'indonesian']),
  LangInfo('tha', 'Thai', 'থাই', ['th', 'thai']),
];

final Map<String, String> _key = () {
  final m = <String, String>{};
  for (final l in kLangs) {
    m[l.code] = l.code;
    for (final a in l.alias) {
      m[a.toLowerCase()] = l.code;
    }
  }
  return m;
}();

final _split = RegExp(r'[^a-z\u0980-\u09ff\u0900-\u097f\u00c0-\u024f]+');

/// a track's language tag and/or title → a code from [kLangs] ('' = unknown)
String normLang(String? a, [String? b]) {
  for (final p in [a, b]) {
    if (p == null) continue;
    final s = p.toLowerCase().trim();
    if (s.isEmpty) continue;
    final tag = s.split(RegExp(r'[-_]')).first;
    if (_key.containsKey(s)) return _key[s]!;
    if (tag.length <= 3 && _key.containsKey(tag)) return _key[tag]!;
    final words = s.split(_split);
    for (final w in words) {
      if (w.length >= 4 && _key.containsKey(w)) return _key[w]!;
    }
    for (final w in words) {
      if (w.length == 3 && _key[w] == w) return w;
    }
  }
  return '';
}

String langLabel(String code, bool bn) {
  for (final l in kLangs) {
    if (l.code == code) return bn ? l.bn : l.en;
  }
  return code;
}

/// one track as the chooser sees it
class LangTrack {
  final String id;
  final String? lang, title;
  const LangTrack(this.id, this.lang, this.title);
}

/// the track id to switch to, or null to leave the player's choice (`current` null = none / off)
String? chooseTrack(List<LangTrack> tracks, List<String> order, List<String> block, String? current) {
  if (tracks.isEmpty) return null;
  String langOf(LangTrack t) => normLang(t.lang, t.title);
  for (final want in order) {
    if (block.contains(want)) continue;
    for (final t in tracks) {
      if (langOf(t) == want) return t.id == current ? null : t.id;
    }
  }
  if (block.isEmpty || current == null) return null;
  LangTrack? cur;
  for (final t in tracks) {
    if (t.id == current) cur = t;
  }
  if (cur == null || !block.contains(langOf(cur))) return null;
  for (final t in tracks) {
    if (!block.contains(langOf(t))) return t.id;
  }
  return null;
}

/// a subtitle the player turned on by itself whose language is blocked → switch it off
bool subBlocked(LangTrack? on, List<String> block) => on != null && block.isNotEmpty && block.contains(normLang(on.lang, on.title));

/// move `code` one place up (-1) or down (+1)
List<String> moveLang(List<String> order, String code, int dir) {
  final i = order.indexOf(code), j = i + dir;
  final out = [...order];
  if (i < 0 || j < 0 || j >= order.length) return out;
  out[i] = out[j];
  out[j] = code;
  return out;
}

/// only known codes, no repeats, nothing blocked
List<String> cleanOrder(List<String>? order, [List<String> block = const []]) {
  final out = <String>[];
  for (final c in order ?? const <String>[]) {
    if (_key[c] == c && !out.contains(c) && !block.contains(c)) out.add(c);
  }
  return out;
}

/// mpv's `alang` / `slang`: each code also as its 2-letter tag ("eng,en,ben,bn")
String mpvLangList(List<String> order) {
  final out = <String>[];
  for (final c in order) {
    out.add(c);
    for (final l in kLangs) {
      if (l.code == c) {
        for (final a in l.alias) {
          if (a.length == 2) {
            out.add(a);
            break;
          }
        }
        // files from older tools use ISO 639-2/B codes
        if (c == 'zho') out.add('chi');
        if (c == 'fra') out.add('fre');
        if (c == 'deu') out.add('ger');
      }
    }
  }
  return out.join(',');
}
