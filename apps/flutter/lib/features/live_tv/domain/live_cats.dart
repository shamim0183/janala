/// Which Live TV categories a channel belongs to. A channel can be in two: Somoy TV is in Bangladesh and in
/// Bangla News, T Sports in Bangladesh and in Sports. Playlists label channels in many ways (or not at all), so
/// the channel's own name and its playlist id ("SomoyTV.bd") decide where the label says too little.
///
/// Same rules, names and test cases as Normal Janala (liveCats.ts).
library;

import '../../../core/types.dart';
import 'isp_channel_probe.dart' show channelQuality;

/// every category, in the order the chips show: (id, English, Bangla). The ids are also what "hidden categories" stores.
const liveCats = [
  ('Bangladesh', 'Bangladesh', 'বাংলাদেশ'),
  ('Bangla News', 'Bangla News', 'বাংলা খবর'),
  ('India Bangla', 'India Bangla', 'ভারতীয় বাংলা'),
  ('Sports', 'Sports', 'খেলা'),
  ('Kids', 'Kids', 'কিডস'),
  ('Movies', 'Movies', 'মুভি'),
  ('Hindi / India', 'Hindi / India', 'হিন্দি / ইন্ডিয়া'),
  ('Music', 'Music', 'গান'),
  ('Islamic', 'Islamic', 'ইসলামিক'),
  ('Religious', 'Religious', 'ধর্মীয়'),
  ('News', 'World News', 'বিশ্বের খবর'),
  ('Documentary', 'Documentary', 'ডকুমেন্টারি'),
  ('English', 'English', 'ইংরেজি'),
  ('Entertainment', 'Entertainment', 'বিনোদন'),
  ('Other', 'Other', 'অন্যান্য'),
];

int liveCatRank(String id) {
  final i = liveCats.indexWhere((c) => c.$1 == id);
  return i < 0 ? 50 : i;
}

(String en, String bn) liveCatNames(String id) {
  final i = liveCats.indexWhere((c) => c.$1 == id);
  return i < 0 ? (id, id) : (liveCats[i].$2, liveCats[i].$3);
}

/// channel names without HD / 1080p / TV …
const _bdNames = {
  'btv', 'btv world', 'btv news', 'btv chattogram', 'sangsad', 'atn bangla', 'atn news', 'channel i', 'ntv', 'rtv', 'boishakhi',
  'banglavision', 'ekushey', 'etv', 'desh', 'mohona', 'maasranga', 'gazi', 'gtv', 'somoy', 'somoy news', 'independent',
  'channel 71', 'ekattor', 'jamuna', 'deepto', 'bijoy', 'nagorik', 'news24', 'news 24', 'asian', 'sa', 'channel 9', 'my', 'dbc',
  'dbc news', 'bangla', 'global', 'ananda', 't sports', 'duronto', 'channel 24', 'channel s', 'ekhon', 'ekotar', 'green',
  'deshi', 'channel 1', 'channel one', 'ena', 'iqra bangla', 'peace tv bangla', 'madani bangla', 'banglavision news', 'alpona',
  'duronto kids', 'ntv europe', 'atn music', 'channel s uk', 'deshebideshe', 'doyel', 'jonmobhumi', 'probashi news',
};
const _inNames = {
  'star jalsha', 'star jalsha movies', 'jalsha movies', 'zee bangla', 'zee bangla cinema', 'zee bangla sonar', 'colors bangla',
  'colors bangla cinema', 'sony aath', 'sun bangla', 'enterr10 bangla', 'aakash aath', 'akash aath', 'ruposhi bangla',
  'abp ananda', 'zee 24 ghanta', '24 ghanta', 'news18 bangla', 'news 18 bangla', 'republic bangla', 'tv9 bangla', 'r plus',
  'kolkata', 'calcutta news', 'dd bangla', 'sangeet bangla', 'khushboo bangla',
  'aakaash aath', 'cine jomjomat', 'dd tripura', 'headlines tripura', 'akd calcutta news', 'ctvn akd plus',
  'ananda barta', 'bhi channel', 'onkar news', 'zillarbarta news', 'zb bhakti', 'zb cartoon', 'zb cinema', 'zb music', 'jtbs classic', 'dhoom music', 'r plus gold', 'sristi',
};
const _newsNames = {
  'btv news', 'atn news', 'somoy', 'somoy news', 'independent', 'channel 71', 'ekattor', 'jamuna', 'news24', 'news 24', 'dbc',
  'dbc news', 'channel 24', 'ekhon', 'banglavision news', 'abp ananda', 'zee 24 ghanta', '24 ghanta', 'kolkata', 'calcutta news',
  'r plus', 'republic bangla', 'tv9 bangla',
};

/// short names that channels abroad use too: Bangla only from a plain local list (no "(1080p)" style tags)
const _sharedNames = {
  'ntv', 'rtv', 'etv', 'gtv', 'sa', 'my', 'asian', 'global', 'green', 'desh', 'ena', 'independent', 'news24', 'news 24',
  'channel 1', 'channel one', 'channel 9', 'channel s', 'ananda', 'bijoy', 'r plus', 'alpona',
};

/// Kolkata channels with everyday names: only when the playlist id says India ("FriendsTV.in")
const _inById = {'friends', 'globe', 'zodiak', 'tara', 'high news'};

final _banglaWord = RegExp(r'bangla|bengali|kolkata|dhaka|বাংলা', caseSensitive: false);
final _tagged = RegExp(r'\((\d{3,4}p|\d{3,4}i)\)|\[(geo-blocked|not 24/7)\]', caseSensitive: false);
final _foreign = RegExp(r'(^|[^a-z])(austria|osterreich|österreich|germany|deutschland|switzerland|netherlands|belgium|france|spain|portugal|italy|greece|cyprus|turkey|turkiye|türkiye|russia|ukraine|belarus|poland|romania|moldova|bulgaria|serbia|croatia|slovenia|slovakia|czechia|czech|hungary|bosnia|kosovo|albania|macedonia|montenegro|kazakhstan|azerbaijan|georgia|armenia|mongolia|china|taiwan|hong kong|japan|korea|vietnam|thailand|indonesia|philippines|nepal|sri lanka|pakistan|iran|iraq|egypt|algeria|morocco|tunisia|nigeria|ghana|kenya|uganda|tanzania|rwanda|south africa|brazil|argentina|chile|peru|bolivia|colombia|ecuador|venezuela|mexico|panama|costa rica|guatemala|honduras|dominican|australia|newfoundland)([^a-z]|$)', caseSensitive: false);

/// brands whose Bangla channels are Indian
final _indian = RegExp(r'(^|[^a-z])(india|indian|kolkata|calcutta|west bengal|tripura|assam|jalsha|zee|star|sony|colors|sun bangla|a?akash|ruposhi|abp|24 ghanta|news ?18|dd|sangeet|khushboo|r plus|enterr ?10|tv ?9|republic|nick|sonic|pogo|disney|discovery|nat ?geo|history|cartoon network|travel ?xp|animal planet|tlc)([^a-z]|$)', caseSensitive: false);

/// well-known channels: their name counts more than the playlist's label (Travelxp is no Hindi film channel)
final _brands = [
  ('Islamic', RegExp(r"(^|[^a-z0-9])(quran|qur'an|makkah|mecca|madinah?|madani|islam|islamic|peace tv|iqra|sunnah|qtv|azan|deen)([^a-z0-9]|$)", caseSensitive: false)),
  ('Sports', RegExp(r'(^|[^a-z0-9])(star sports|sony sports|sony ten|ten [1-5]|eurosport|espn|willow|wwe|bein|t sports|ptv sports)([^a-z0-9]|$)', caseSensitive: false)),
  ('Kids', RegExp(r'(^|[^a-z0-9])(cartoon network|discovery kids|nick|nickelodeon|nick jr|sonic|pogo|disney (channel|junior|jr|xd|international)|hungama|cbeebies|boomerang|baby ?tv)([^a-z0-9]|$)', caseSensitive: false)),
  ('Documentary', RegExp(r'(^|[^a-z0-9])(discovery|nat ?geo|national geographic|animal planet|history ?tv ?18|tlc|bbc earth|love nature|travel ?xp|food ?xp|food food|fox life)([^a-z0-9]|$)', caseSensitive: false)),
  ('Movies', RegExp(r'(^|[^a-z0-9])(star gold|star movies|sony max|sony pix|zee cinema|zee action|zee bollywood|zee classic|colors cineplex|and pictures|hbo|b4u movies|movies now|mnx|romedy now)([^a-z0-9]|$)', caseSensitive: false)),
  ('Music', RegExp(r'(^|[^a-z0-9])(mtv|9xm|9x jalwa|b4u music|zee music|mastii|vh1)([^a-z0-9]|$)', caseSensitive: false)),
  ('News', RegExp(r'(^|[^a-z0-9])(aaj ?tak|ndtv|cnn|cnbc|al ?jazeera|republic|wion|times now|france 24|trt world|bbc (world|news)|abp news|zee news)([^a-z0-9]|$)', caseSensitive: false)),
  ('Hindi / India', RegExp(r'(^|[^a-z0-9])(star plus|star bharat|star utsav|sony (tv|sab|pal|entertainment)|zee tv|zee anmol|and tv|dangal|shemaroo tv|big magic)([^a-z0-9]|$)', caseSensitive: false)),
];

/// otherwise the label counts, and words in the name only where the label says little (first match wins)
final _byName = [
  ('Sports', RegExp(r'(^|[^a-z])(sports?|cricket|football|sony ten|ten [1-5]|eurosport|espn|willow|wwe|bein|laliga|nba|fifa)([^a-z]|$)', caseSensitive: false)),
  ('Kids', RegExp(r'(^|[^a-z])(kids?|cartoons?|cartoon network|nick|nickelodeon|sonic|pogo|disney|hungama|baby ?tv|cbeebies|junior|boomerang|toons?|duronto)([^a-z]|$)', caseSensitive: false)),
  ('Music', RegExp(r'(^|[^a-z])(music|mtv|9x ?m|9x jalwa|zoom|mastii|vh1|sangeet)([^a-z]|$)', caseSensitive: false)),
  ('Documentary', RegExp(r'(^|[^a-z])(discovery|nat ?geo|national geographic|animal planet|history|tlc|bbc earth|love nature|science|travel ?xp|travel)([^a-z]|$)', caseSensitive: false)),
  ('Movies', RegExp(r'(^|[^a-z])(movies?|cinema|cineplex|films?|hbo|star gold|sony max|sony pix|and pictures|b4u|mnx|romedy|flix|axn)([^a-z]|$)|&pictures', caseSensitive: false)),
  ('News', RegExp(r'(^|[^a-z])(news|aaj ?tak|ndtv|cnn|cnbc|bbc world|al ?jazeera|republic|dw|france 24|trt world|bloomberg|wion|times now|news ?18)([^a-z]|$)', caseSensitive: false)),
  ('Hindi / India', RegExp(r'(^|[^a-z])(star plus|star bharat|star utsav|sony (tv|sab|pal|entertainment)|sony sab|zee tv|zee anmol|colors|and tv|dangal|shemaroo|big magic)([^a-z]|$)|&tv', caseSensitive: false)),
];

final _brackets = RegExp(r'\([^)]*\)|\[[^\]]*\]');
final _notWord = RegExp(r'[^a-z0-9]+');
final _extra = RegExp(r'\b(hd|fhd|uhd|sd|4k|live|bd|backup|server|ch\d*|tv)\b');
final _spaces = RegExp(r'\s+');
String _liveKey(String name) =>
    name.toLowerCase().replaceAll(_brackets, ' ').replaceAll(_notWord, ' ').replaceAll(_extra, ' ').replaceAll(_spaces, ' ').trim();

final _idCountryRe = RegExp(r'^[^\s.]+\.([a-z]{2})(@[^@]*)?$');
const _notCountries = {'tv', 'hd', 'sd', 'fm', 'io', 'co'};

/// the country in a playlist id: "SomoyTV.bd@SD" → bd ('' when the id says nothing)
String _idCountry(String id, String name) {
  if (id.isEmpty || id == name) return '';
  final cc = _idCountryRe.firstMatch(id)?[1] ?? '';
  return _notCountries.contains(cc) ? '' : cc;
}

/// what the playlist's label says: '' = nothing useful
String _fromLabel(String raw) {
  final l = raw.toLowerCase();
  bool has(List<String> words) => words.any(l.contains);
  if (has(['sport', 'cricket', 'football'])) return 'Sports';
  if (has(['news', 'business', 'weather'])) return 'News';
  if (has(['movie', 'cinema', 'film'])) return 'Movies';
  if (has(['kid', 'cartoon', 'anim'])) return 'Kids';
  if (has(['hindi', 'india', 'bollywood'])) return 'Hindi / India';
  if (has(['english', 'hollywood'])) return 'English';
  if (has(['music'])) return 'Music';
  if (has(['docu', 'science', 'nature', 'history', 'travel', 'educat', 'outdoor'])) return 'Documentary';
  if (has(['islam', 'quran'])) return 'Islamic';
  if (has(['relig', 'devotion', 'bhakti'])) return 'Religious'; // of any faith: only a name or label that says so is Islamic
  if (has(['entertain', 'general', 'drama', 'lifestyle', 'comedy', 'cultur', 'family', 'series', 'classic', 'cooking'])) return 'Entertainment';
  return '';
}

const _vague = {'', 'Entertainment', 'English', 'Hindi / India'};

/// 2 = Bangladesh, 1 = India Bangla, 0 = not a Bangla channel
int _regionOf(String raw, String name, String id) {
  final key = _liveKey(name);
  final cc = _idCountry(id, name);
  if (cc == 'bd') return 2;
  final label = raw.trim().toLowerCase();
  final banglaLabel = label.contains('bangla') || label.contains('bengali') || label.contains('kolkata') || label == 'bd';
  final known = _bdNames.contains(key) || _inNames.contains(key) || (cc == 'in' && _inById.contains(key));
  if (!_banglaWord.hasMatch(name)) {
    // "RTV (Austria)", "NTV (Turkiye)": the same short names abroad
    if (_foreign.hasMatch(name) || (cc.isNotEmpty && !const {'in', 'uk', 'us', 'ca', 'au'}.contains(cc))) return 0;
    if (cc == 'in' && _bdNames.contains(key)) return 0; // News 24 of India is a Hindi channel
    // a playlist can call far too much "Bangla" (Dutch "RTV …"): a tagged, unknown name needs more than the label
    if (!known && (!banglaLabel || _fromLabel(label) == 'Sports' || _tagged.hasMatch(name))) return 0;
    final sure = cc == 'in' || (cc == 'uk' && key == 'channel s');
    if (!banglaLabel && !sure && _sharedNames.contains(key) && _tagged.hasMatch(name)) return 0;
  }
  if (cc == 'in' || _inNames.contains(key)) return 1;
  if (_bdNames.contains(key)) return 2;
  return _indian.hasMatch(name) || label.contains('kolkata') || label.contains('india') || label.contains('west bengal') ? 1 : 2;
}

typedef LiveInfo = ({int region, List<String> cats});

// lists of thousands of channels are sorted and filtered on every rebuild: each channel is worked out once
final _memo = <(String?, String, String), LiveInfo>{};

LiveInfo liveInfo(Channel c) {
  final k = (c.category, c.name, c.id);
  final had = _memo[k];
  if (had != null) return had;
  if (_memo.length > 20000) _memo.clear();
  return _memo[k] = _work(c.category ?? '', c.name, c.id);
}

String? _match(List<(String, RegExp)> rules, String name) => rules.where((r) => r.$2.hasMatch(name)).firstOrNull?.$1;

LiveInfo _work(String raw, String name, String id) {
  final region = _regionOf(raw, name, id);
  var type = _fromLabel(raw);
  if (region > 0 && _newsNames.contains(_liveKey(name))) {
    type = 'News';
  } else {
    type = _match(_brands, name) ?? (_vague.contains(type) ? _match(_byName, name) : null) ?? type;
  }
  // Indian channels in every language of India
  if (region == 0 && (type.isEmpty || type == 'Entertainment') && _idCountry(id, name) == 'in') type = 'Hindi / India';
  if (region == 0) return (region: 0, cats: [type.isEmpty ? 'Other' : type]);
  final home = region == 2 ? 'Bangladesh' : 'India Bangla';
  if (_vague.contains(type)) return (region: region, cats: [home]);
  return (region: region, cats: [home, type == 'News' ? 'Bangla News' : type]);
}

/// A channel abroad with the name of a Bangla channel ("NTV (Turkiye)", "RTV (Austria)") is a channel of its own, not one
/// more copy of the Bangla one: added to the key that puts copies together. '' for every other channel.
String abroadTag(Channel c) {
  final key = _liveKey(c.name);
  if (!(_bdNames.contains(key) || _inNames.contains(key)) || liveInfo(c).region > 0) return '';
  final cc = _idCountry(c.id, c.name);
  return '~${_foreign.firstMatch(c.name)?[2]?.toLowerCase() ?? (cc.isNotEmpty ? cc : 'abroad')}';
}

/// One channel, many copies with different labels: the copy that says the most speaks for all.
LiveInfo liveInfoOfCopies(List<Channel> copies) {
  final all = copies.map(liveInfo).toList();
  return all.where((x) => x.region > 0).firstOrNull ??
      all.where((x) => x.cats.first != 'Other').firstOrNull ??
      all.firstOrNull ??
      (region: 0, cats: const ['Other']);
}

/// The hidden categories as they are now: before 22 Dec 2026 both Bangla categories were one, "Bangla".
Set<String> currentHidden(Iterable<String> ids) => {
      for (final x in ids) ...(x == 'Bangla' ? const ['Bangladesh', 'India Bangla'] : [x]),
    };

/// A channel is hidden once every category it is in is hidden.
bool isLiveHidden(List<String> cats, Set<String> hidden) => cats.every(hidden.contains);

/// Every list: Bangladesh, India Bangla, then the rest; inside each what answers quickest here ([speed], in steps), then
/// the best picture (4K, Full HD, HD, SD).
List<Channel> liveOrder(List<Channel> list, {int Function(Channel c)? speed}) {
  final at = [for (final (i, c) in list.indexed) (liveInfo(c).region, channelQuality(c.name), i, speed?.call(c) ?? 0)]..sort((a, b) {
      if (a.$1 != b.$1) return b.$1 - a.$1;
      if (a.$4 != b.$4) return a.$4 - b.$4;
      return a.$2 != b.$2 ? b.$2 - a.$2 : a.$3 - b.$3;
    });
  return [for (final x in at) list[x.$3]];
}
