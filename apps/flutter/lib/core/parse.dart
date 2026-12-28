/// Turns messy BDIX file / folder names into clean metadata (port of packages/core/src/parse.ts).
///   "Death of a Unicorn (2025) 1080p BluRay x265 HEVC ESub [Dual Audio][Hindi 5.1+English 5.1] -HDHub.mkv"
///   → title "Death of a Unicorn", year 2025, quality "1080p", tags Dual Audio, Hindi, English, HEVC
library;

import 'types.dart';

class ParsedName {
  final String title;
  final int? year;
  final String? quality;
  final int? season;
  final int? episode;
  final bool isSeries;
  final List<String> tags;
  const ParsedName({required this.title, this.year, this.quality, this.season, this.episode, required this.isSeries, required this.tags});
}

RegExp _re(String p) => RegExp(p, caseSensitive: false);

final _quality = _re(r'\b(2160p|4k|uhd|1080p|720p|576p|480p|360p)\b');
final _noise = _re(
    r'\b(bluray|blu-ray|brrip|bdrip|web-?dl|web-?rip|webrip|hdrip|dvdrip|dvdscr|hdtv|hdcam|cam-?rip|camrip|hdts|predvd|amzn|nf|dsnp|hmax|zee5|hotstar|x264|x265|h\.?264|h\.?265|hevc|avc|10bit|8bit|aac|ac3|eac3|ddp?\d?\.?\d?|dts|atmos|esub|msub|subs?|dual[ .-]?audio|multi[ .-]?audio|hindi|english|bangla|bengali|tamil|telugu|korean|org|uncut|extended|remastered|proper|repack|completed?|tv[ .-]?series|tv[ .-]?mini[ .-]?series|web[ .-]?series)\b');
const _langs = {
  'hindi': 'Hindi',
  'english': 'English',
  'bangla': 'Bangla',
  'bengali': 'Bangla',
  'tamil': 'Tamil',
  'telugu': 'Telugu',
  'korean': 'Korean',
  'japanese': 'Japanese',
  'chinese': 'Chinese',
  'malayalam': 'Malayalam',
  'kannada': 'Kannada',
};
final _langRes = {for (final e in _langs.entries) _re('\\b${e.key}\\b'): e.value};
final _videoExt = _re(r'\.(mkv|mp4|m4v|avi|mov|wmv|webm|ts|m2ts|mpg|mpeg|flv|3gp)$');

int _search(String s, RegExp re) => re.firstMatch(s)?.start ?? -1;

ParsedName parseName(String raw) {
  var s = raw.replaceAll(RegExp(r'/+$'), '');
  s = s.replaceAll(_videoExt, '');
  final tags = <String>{};

  if (_re(r'dual[ .-]?audio').hasMatch(s)) tags.add('Dual Audio');
  if (_re(r'\b(hevc|x265|h\.?265)\b').hasMatch(s)) tags.add('HEVC');
  if (_re(r'\b(cam-?rip|hdcam|hdts|camrip|predvd)\b').hasMatch(s)) tags.add('CAM');
  for (final e in _langRes.entries) {
    if (e.key.hasMatch(s)) tags.add(e.value);
  }

  final q = _quality.firstMatch(s)?.group(1)?.toLowerCase();
  final quality = q == null ? null : (q == '4k' || q == 'uhd' ? '2160p' : q);

  // Season / episode
  int? season;
  int? episode;
  final se = _re(r'\bS(\d{1,2})[ ._-]?E(\d{1,3})\b').firstMatch(s) ?? RegExp(r'\b(\d{1,2})x(\d{2,3})\b').firstMatch(s);
  if (se != null) {
    season = int.parse(se.group(1)!);
    episode = int.parse(se.group(2)!);
  } else {
    final sOnly = _re(r'\bSeason[ ._-]?(\d{1,2})\b').firstMatch(s) ?? _re(r'\bS(\d{1,2})\b(?![ ._-]?E)').firstMatch(s);
    if (sOnly != null) season = int.parse(sOnly.group(1)!);
    final eOnly = _re(r'\b(?:Episode|Ep|E)[ ._-]?(\d{1,3})\b').firstMatch(s);
    if (eOnly != null) episode = int.parse(eOnly.group(1)!);
  }
  final isSeries = season != null || _re(r'\b(tv[ .-]?series|tv[ .-]?mini[ .-]?series|web[ .-]?series|season)\b').hasMatch(s);

  // Year: prefer "(2025)" style, then a free-standing 19xx/20xx that isn't the whole name
  int? year;
  final yParen = _re(r'[([]\s*(?:TV (?:Mini )?Series\s*)?((?:19|20)\d{2})\s*(?:[–-]\s*(?:(?:19|20)\d{2})?\s*)?[)\]]').firstMatch(s);
  final yFree = RegExp(r'(?:^|[\s._-])((?:19|20)\d{2})(?=$|[\s._)\]-])').allMatches(s).map((m) => m.group(1)!).toList();
  if (yParen != null) {
    year = int.parse(yParen.group(1)!);
  } else if (yFree.isNotEmpty) {
    year = int.parse(yFree[yFree.length > 1 ? yFree.length - 1 : 0]);
  }
  if (year != null && (year < 1900 || year > DateTime.now().year + 2)) year = null;

  // Title = text before the first year / quality / SxxEyy / bracket marker
  var cut = s.length;
  final markers = <int?>[
    yParen?.start,
    year != null ? _search(s, RegExp('(?:^|[\\s._-])\\(?$year\\b')) : -1,
    _search(s, _quality),
    _search(s, _re(r'\bS\d{1,2}[ ._-]?E\d{1,3}\b')),
    _search(s, _re(r'\bSeason[ ._-]?\d')),
    s.indexOf('['),
    _search(s, _re(r'\((?:TV|Web)\b')),
  ];
  for (final m in markers) {
    if (m != null && m > 0 && m < cut) cut = m;
  }
  var title = s.substring(0, cut);
  title = title
      .replaceAll(RegExp(r'[._]+'), ' ')
      .replaceAll(_noise, ' ')
      .replaceAll(RegExp(r'[(\[{]\s*[)\]}]'), ' ')
      .replaceAll(RegExp(r'\s*-\s*$'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
  // "Avatar-Fire and Ash" → "Avatar: Fire and Ash"
  title = title.replaceAllMapped(RegExp(r'(\w)-([A-Z])'), (m) => '${m[1]}: ${m[2]}');
  if (title.isEmpty) title = s.replaceAll(RegExp(r'[._]+'), ' ').trim();

  return ParsedName(title: title, year: year, quality: quality, season: season, episode: episode, isSeries: isSeries, tags: tags.toList());
}

const _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', 'ō': 'o', 'ū': 'u', 'ā': 'a', 'ē': 'e', 'ī': 'i',
};

/// lower-case and drop accents (Dart has no NFKD): "Amélie" → "amelie"
String fold(String s) {
  final low = s.toLowerCase();
  final b = StringBuffer();
  for (final r in low.runes) {
    final ch = String.fromCharCode(r);
    b.write(_accents[ch] ?? ch);
  }
  return b.toString();
}

/// Normalised key used to merge the same title across servers.
String titleKey(String title, int? year, String type) {
  final t = fold(title)
      .replaceAll('&', 'and')
      .replaceAll(RegExp(r'\b(the|a|an)\b'), '')
      .replaceAll(RegExp(r'[^a-z0-9ঀ-৿]+'), '');
  return '$type:$t:${year ?? ''}';
}

/// Is this folder name just a grouping folder ("2025", "(2024) 1080p", "1995 & Before", "Season 1")?
bool isGroupingFolder(String name) {
  final n = name.trim();
  return _re(r'^\(?\s*(19|20)\d{2}\s*\)?\s*(1080p|720p|480p|2160p|4k)?\s*(&\s*before|and\s*before)?$').hasMatch(n) ||
      RegExp(r'^(19|20)\d{2}\s*[-–]\s*(19|20)\d{2}$').hasMatch(n) ||
      _re(r'^(season|s)\s*\d{1,2}$').hasMatch(n) ||
      _re(r'^[a-z0-9]$').hasMatch(n) ||
      _re(r'^(#|0-9|a-z|[a-z]\s*-\s*[a-z])$').hasMatch(n) ||
      _re(r'^(1080p|720p|480p|2160p|4k|hd|uhd|full ?hd)$').hasMatch(n);
}

/// Folders that never contain films/series.
bool isJunkFolder(String name) {
  final n = name.trim();
  return _re(r'^(pc |android |console |computer |kids |racing |strategy )?(games?|softwares?|apps?|applications?)$').hasMatch(n) ||
      _re(r'^(e-?books?|comics?|tutorials?|tutorials? (&|and) training|training|music|audiophile music|drivers?|os|windows|linux|mac ?os|smart ?phone|z?pending|_h5ai|cgi-bin|node_modules|vendor|assets|css|js|wp-content|wp-includes|\.git|icons?|lost\+found|subtitles?|islamic content)$')
          .hasMatch(n) ||
      _re(r'\b(software|e-?books?)\b').hasMatch(n);
}

/// Map folder names / site categories to the app's canonical rows.
final _categoryRules = <(RegExp, String)>[
  (_re(r'\b(anime)\b'), 'Anime'),
  (_re(r'\b(animation|animated|cartoon|kids|kidz)\b'), 'Animation'),
  (_re(r'\b(documentar(y|ies)|documentry)\b'), 'Documentary'),
  (_re(r'\b(wwe|aew|wrestling|ufc)\b'), 'Wrestling'),
  (_re(r'\b(award|tv shows?|reality)\b'), 'TV Shows'),
  (_re(r'\b(kolkata|bangla|bengali|bangladeshi|indian bangla)\b'), 'Bangla'),
  (_re(r'\b(hindi|bollywood)\b'), 'Hindi'),
  (_re(r'\b(south|tamil|telugu|malayalam|kannada)\b'), 'South Indian'),
  (_re(r'\b(korean|k-?drama)\b'), 'Korean'),
  (_re(r'\b(chinese|japanese|turkish|turkey|indonesian|foreign|other|italy|pakistani|punjabi)\b'), 'Foreign'),
  (_re(r'\b(english|hollywood)\b'), 'English'),
  (_re(r'\b(dual audio|dubbed)\b'), 'Dual Audio'),
  (_re(r'\b(4k|2160p|uhd)\b'), '4K'),
  (_re(r'\b(3d)\b'), '3D'),
  (_re(r'\b(imdb[ ._-]*top|top[ ._-]*250)\b'), 'IMDb Top'),
];

List<String> categorize(List<String?> texts) {
  final out = <String>{};
  final joined = texts.whereType<String>().where((t) => t.isNotEmpty).join(' / ');
  for (final (re, cat) in _categoryRules) {
    if (re.hasMatch(joined)) out.add(cat);
  }
  return out.toList();
}

bool looksLikeSeriesContainer(String path) =>
    _re(r'\b(tv|web)[ &-]*(series|shows?)\b|\bseries\b|\bserials?\b|\bseason\b|\bdrama\b|\banime & cartoon tv\b').hasMatch(path);

/// a copy filmed in a cinema (CAM / TS), read from a file or folder name (same rule as packages/core parse.ts)
final _camName = RegExp(r'\b((hd|hq)[ -]?cam|cam[ -]?rip|hd[ -]?t[sc]|telesync|predvd|(2160|1080|720|480)p (hindi |bangla |english )?cam)\b', caseSensitive: false);
bool isCamName(String name) {
  var s = name;
  if (s.contains('%')) {
    try {
      s = Uri.decodeComponent(s);
    } catch (_) {
      s = s.replaceAll(RegExp(r'%[0-9a-fA-F]{2}'), ' ');
    }
  }
  return _camName.hasMatch(s.replaceAll(RegExp(r'[._+]'), ' '));
}

/// Settings → "Hide CAM prints" (#148): is this server copy a CAM print?
bool isCamItem(RawItem it) => it.tags.contains('CAM') || isCamName(it.title) || isCamName(it.ref);

/// the files without CAM prints
List<MediaFile> withoutCam(List<MediaFile> files) => [for (final f in files) if (!isCamName('${f.name} ${f.url}')) f];
