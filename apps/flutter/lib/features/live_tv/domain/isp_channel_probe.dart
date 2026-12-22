/// Domain logic for ranking sports channels on the user's own ISP IPTV first,
/// with hyphen-safe name normalization and series/team-aware broadcaster matching.
library;

import '../../../core/types.dart';
import '../presentation/screens/football_screen.dart';

const Map<String, List<String>> leagueChannelKeywords = {
  'eng.1': ['star sports select 1', 'star sports select 2', 'star sports select', 'star sports 1', 'bein sports', 't sports'],
  'uefa.champions': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'uefa.europa': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'esp.1': ['t sports', 'sports 18', 'bein sports', 'sony sports', 'star sports'],
  'ita.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'ger.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'fra.1': ['bein sports', 'sports 18', 'sony sports', 't sports', 'star sports'],
  'cricket': ['star sports 1', 'star sports 2', 't sports', 'sony sports ten 5', 'sony sports ten 1', 'sony sports', 'ptv sports', 'a sports', 'willow', 'gazi tv', 'gtv'],
};

/// Normalizes hyphens, underscores, and extra punctuation so `T-SPORTS-HD` matches `t sports`.
String normalizeChannelName(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// Canonical TV channel identity so `T-SPORTS-HD`, `T Sports`, and `T-Sports FHD`
/// all resolve to the same physical broadcast channel (`t sports`) and cannot be
/// assigned to two simultaneous live matches at once.
String canonicalChannelKey(String name) => normalizeChannelName(name)
    .replaceAll(RegExp(r'\b(hd|fhd|uhd|sd|4k|live|bd|backup|server|ch\d*)\b'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Domestic first-class / minor tournaments that are not televised on BD/South-Asia IPTV sports channels.
bool isUnbroadcastDomestic(FbMatch match) {
  if (match.code != 'cricket') return false;
  final text = normalizeChannelName('${match.league} ${match.home} ${match.away}');
  return RegExp(
    r'\b(csa 4 day|logan cup|plunket shield|sheffield shield|ranji trophy|duleep trophy|vijay hazare|syed mushtaq|quaid e azam|county championship|one day cup|ford trophy|super smash|marsh cup)\b',
  ).hasMatch(text);
}

/// Picks STRICT verified South Asia / BD broadcaster preference order for [match].
/// Returns empty list when a tournament has no verified TV broadcaster — so the UI
/// honestly shows "Score only" instead of falsely guessing a channel.
List<String> keywordsForMatch(FbMatch match) {
  if (match.code != 'cricket') {
    return leagueChannelKeywords[match.code] ?? const [];
  }
  if (isUnbroadcastDomestic(match)) return const [];

  final text = normalizeChannelName('${match.league} ${match.home} ${match.away}');

  // Bangladesh / BPL / Asia Cup
  if (RegExp(r'\b(ban|bangladesh|bpl|asia cup)\b').hasMatch(text)) {
    return const ['t sports', 'gazi tv', 'gtv'];
  }
  // ILT20 (South Asia TV rights: Zee network — NOT T Sports)
  if (RegExp(r'\b(ilt20|international league t20)\b').hasMatch(text)) {
    return const ['zee cinema', 'zee tv', 'and pictures', 'zee action', 'zee anmol cinema'];
  }
  // Indian Street Premier League (ISPL — airs on T Sports / Sony Sports Ten 2 in BD)
  if (RegExp(r'\b(ispl|indian street premier|street premier|chs|mam)\b').hasMatch(text)) {
    return const ['t sports', 'sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1'];
  }
  // Pakistan / PSL
  if (RegExp(r'\b(pak|pakistan|psl)\b').hasMatch(text)) {
    return const ['ptv sports', 'a sports', 't sports', 'sony sports ten 5'];
  }
  // England / South Africa / Sri Lanka / West Indies / Zimbabwe / Ireland bilateral
  if (RegExp(r'\b(england|eng|south africa|sa w|sa|sri lanka|sl|west indies|wi|zimbabwe|zim|ireland|ire)\b').hasMatch(text)) {
    return const ['sony sports ten 5', 'sony ten 5', 'sony sports 5', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 2', 'sony ten 2', 'sony sports', 'supersport'];
  }
  // India / IPL / Australia / New Zealand / BBL / ICC World Cup / Champions Trophy / Ashes
  if (RegExp(r'\b(australia|aus|new zealand|nz|india|ind|ipl|bbl|big bash|icc|world cup|champions trophy|ashes|wpl)\b').hasMatch(text)) {
    return const ['star sports 1', 'star sports 2', 'star sports select 1', 'star sports select 2', 'star sports', 'willow'];
  }
  // Unknown / unverified tournament: never guess a random sports channel!
  return const [];
}

/// True when the channel URL looks like a local ISP / BDIX IPTV IP (rather than a global public playlist).
bool isLocalIspChannelUrl(String url) {
  final uri = Uri.tryParse(url);
  final host = uri?.host.toLowerCase() ?? '';
  if (host.isEmpty) return false;
  if (host.endsWith('.bd') || host.endsWith('.local')) return true;
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(host);
  if (m == null) return false;
  final a = int.tryParse(m.group(1)!) ?? 0;
  final b = int.tryParse(m.group(2)!) ?? 0;
  if (a == 10 || a == 103) return true; // Private ISP / BD APNIC BDIX ranges
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 192 && b == 168) return true;
  if (a == 100 && b >= 64 && b <= 127) return true; // CGNAT ISP IPTV
  return true; // Direct numeric IPv4 IPTV servers in BD are overwhelmingly local ISP
}

/// Short host/IP label for display on verified active ISP match cards.
String channelHostLabel(String url) => Uri.tryParse(url)?.host ?? '';

/// Collapses messy M3U group-title strings (`News;Sports`, `SPORTS CHANNELS`, `Undefined`) into clean categories.
/// Picture quality from a channel's name: 4 = 4K, 3 = Full HD / 1080, 2 = HD / 720 (or unknown), 1 = SD / 576 / 480 / 360.
/// Same as Normal Janala's channelQuality.
int channelQuality(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'\b(4k|uhd|2160p?)\b').hasMatch(n)) return 4;
  if (RegExp(r'\b(fhd|full ?hd|1080[pi]?)\b').hasMatch(n)) return 3;
  if (RegExp(r'\b(sd|576[pi]?|480[pi]?|360[pi]?|240[pi]?|low)\b').hasMatch(n)) return 1;
  return 2;
}

/// Bangladeshi and Kolkata Bangla channels (name without HD / 1080p / TV …). Same list as Normal Janala.
const _banglaNames = {
  'btv', 'btv world', 'btv news', 'btv chattogram', 'sangsad', 'atn bangla', 'atn news', 'channel i', 'ntv', 'rtv', 'boishakhi',
  'banglavision', 'ekushey', 'etv', 'desh', 'mohona', 'maasranga', 'gazi', 'gtv', 'somoy', 'somoy news', 'independent', 'channel 71',
  'ekattor', 'jamuna', 'deepto', 'bijoy', 'nagorik', 'news24', 'news 24', 'asian', 'sa', 'channel 9', 'my', 'dbc news', 'bangla', 'global',
  'ananda', 't sports', 'duronto', 'channel 24', 'channel s', 'ekhon', 'ekotar', 'green', 'deshi', 'star jalsha', 'jalsha movies',
  'zee bangla', 'zee bangla cinema', 'colors bangla', 'sony aath', 'sun bangla', 'enterr10 bangla', 'aakash aath', 'ruposhi bangla',
  'abp ananda', 'zee 24 ghanta', 'news18 bangla', 'r plus', 'kolkata tv', 'calcutta news', 'dd bangla', 'sangeet bangla',
  'khushboo bangla', 'channel 1', 'channel one', 'ena', 'iqra bangla', 'peace tv bangla', 'madani bangla', 'banglavision news', 'alpona',
  'duronto kids', 'ntv europe', 'atn music', 'channel s uk',
};

/// Category for a channel. A playlist can label far too much "Bangla" (Dutch / Chilean "RTV …" channels showed up
/// there): an iptv-org-style name ("… (1080p)") that is no known Bangla channel and says nothing Bangla goes to
/// Other. Channels from local ISP lists (no such tags) keep their label. Same rule as Normal Janala.
String cleanLiveCategory(String? raw, [String? name]) {
  final cat = _cleanLiveCategoryRaw(raw);
  if (cat != 'Bangla' || name == null || _banglaWord.hasMatch(name)) return cat;
  if (_foreign.hasMatch(name)) return 'Other'; // "RTV (Austria)", "NTV (Turkiye)": the same short names abroad
  if (!_tagged.hasMatch(name)) return cat;
  return _banglaNames.contains(_banglaKey(name)) ? cat : 'Other';
}

final _banglaWord = RegExp(r'bangla|bengali|kolkata|bangladesh|dhaka|বাংলা', caseSensitive: false);
final _tagged = RegExp(r'\((\d{3,4}p|\d{3,4}i)\)|\[(geo-blocked|not 24/7)\]', caseSensitive: false);
final _foreign = RegExp(r'(^|[^a-z])(austria|osterreich|österreich|germany|deutschland|switzerland|netherlands|belgium|france|spain|portugal|italy|greece|cyprus|turkey|turkiye|türkiye|russia|ukraine|belarus|poland|romania|moldova|bulgaria|serbia|croatia|slovenia|slovakia|czechia|czech|hungary|bosnia|kosovo|albania|macedonia|montenegro|kazakhstan|azerbaijan|georgia|armenia|mongolia|china|taiwan|hong kong|japan|korea|vietnam|thailand|indonesia|philippines|nepal|sri lanka|pakistan|iran|iraq|egypt|algeria|morocco|tunisia|nigeria|ghana|kenya|uganda|tanzania|rwanda|south africa|brazil|argentina|chile|peru|bolivia|colombia|ecuador|venezuela|mexico|panama|costa rica|guatemala|honduras|dominican|australia|newfoundland)([^a-z]|$)', caseSensitive: false);

/// short names that channels abroad use too: Bangla only from a plain local list (no "(1080p)" style tags)
final _sharedNames = 'ntv,rtv,etv,gtv,sa,my,asian,global,green,desh,ena,independent,news24,news 24,channel 1,channel one,channel 9,channel s,ananda,bijoy,r plus,alpona'.split(',').toSet();

String _banglaKey(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .replaceAll(RegExp(r'\b(hd|fhd|uhd|sd|4k|live|bd|backup|server|ch\d*|tv|channel tv)\b'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

final _isBangla = <(String?, String), bool>{};

/// Bangla channels and Bangla news, whatever category their playlist gives them (Somoy TV is often under "News").
/// Remembered: Live TV asks for thousands of channels on every rebuild. Same rule as Normal Janala.
bool isBanglaChannel(String? category, String name) => _isBangla[(category, name)] ??= () {
      if (cleanLiveCategory(category, name) == 'Bangla' || _banglaWord.hasMatch(name)) return true;
      if (_foreign.hasMatch(name)) return false;
      final key = _banglaKey(name);
      return _banglaNames.contains(key) && !(_sharedNames.contains(key) && _tagged.hasMatch(name));
    }();

/// Every list: Bangla first, then the best picture (4K, Full HD, HD, SD); otherwise the order stays.
List<Channel> liveOrder(List<Channel> list) {
  final at = [
    for (final (i, c) in list.indexed) (isBanglaChannel(c.category, c.name) ? 1 : 0, channelQuality(c.name), i),
  ]..sort((a, b) {
      if (a.$1 != b.$1) return b.$1 - a.$1;
      return a.$2 != b.$2 ? b.$2 - a.$2 : a.$3 - b.$3;
    });
  return [for (final x in at) list[x.$3]];
}

String _cleanLiveCategoryRaw(String? raw) {
  final l = (raw ?? '').toLowerCase().trim();
  if (l.isEmpty || l == 'undefined' || l == 'uncategorized' || l == 'unknown') return 'Other';
  if (l.contains('sport') || l.contains('cricket') || l.contains('football')) return 'Sports';
  if (l.contains('bangla') || l == 'bd' || l.contains('bengali')) return 'Bangla';
  if (l.contains('news')) return 'News';
  if (l.contains('movie') || l.contains('cinema') || l.contains('film')) return 'Movies';
  if (l.contains('kid') || l.contains('cartoon') || l.contains('anim')) return 'Kids';
  if (l.contains('hindi') || l.contains('india') || l.contains('bollywood')) return 'Hindi / India';
  if (l.contains('english') || l.contains('hollywood')) return 'English';
  if (l.contains('music')) return 'Music';
  if (l.contains('docu') || l.contains('science') || l.contains('nature') || l.contains('history')) return 'Documentary';
  if (l.contains('islam') || l.contains('relig') || l.contains('quran')) return 'Islamic';
  if (l.contains('entertain') || l.contains('general') || l.contains('drama') || l.contains('lifestyle')) return 'Entertainment';
  return 'Other';
}

/// Returns ordered unique candidate channels for [match] that STRICTLY match the match's broadcaster
/// (never falls back to unrelated golf/wrestling/generic sports channels).
List<Channel> pickMatchCandidates(FbMatch match, List<Channel> all, {int limit = 12}) {
  final prefs = keywordsForMatch(match);
  if (prefs.isEmpty) return const [];
  final scored = <(Channel, int)>[];
  final seenIds = <String>{};

  for (var i = 0; i < all.length; i++) {
    final c = all[i];
    if (!seenIds.add(c.id)) continue;
    final normName = normalizeChannelName(c.name);
    final padded = ' $normName ';
    var kwRank = -1;
    for (var k = 0; k < prefs.length; k++) {
      if (padded.contains(' ${prefs[k]} ')) {
        kwRank = k;
        break;
      }
    }
    // Strict broadcaster match only: never open random unrelated sports/wrestling channels!
    if (kwRank < 0) continue;

    final localBonus = isLocalIspChannelUrl(c.url) ? 1000 : 0;
    final kwScore = 300 - kwRank * 20;
    final orderBonus = (50 - (i ~/ 200)).clamp(0, 50);
    scored.add((c, localBonus + kwScore + orderBonus));
  }

  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return scored.take(limit).map((e) => e.$1).toList();
}

/// Assigns at most ONE physical TV channel per live match so the same channel
/// (e.g. `T-SPORTS-HD`) can NEVER appear on two simultaneous live matches.
Map<String, Channel?> assignExclusiveChannels(
  List<FbMatch> liveMatches,
  Map<String, List<Channel>> activeCandidatesByMatch,
) {
  final assigned = <String, Channel?>{};
  final usedKeys = <String>{};
  for (final m in liveMatches) {
    final cands = activeCandidatesByMatch[m.id] ?? const [];
    Channel? picked;
    for (final c in cands) {
      final key = canonicalChannelKey(c.name);
      if (key.isEmpty || !usedKeys.contains(key)) {
        picked = c;
        if (key.isNotEmpty) usedKeys.add(key);
        break;
      }
    }
    assigned[m.id] = picked;
  }
  return assigned;
}
