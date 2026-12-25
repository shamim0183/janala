/// Which Live TV categories a channel belongs to. A channel can be in two: Somoy TV is in Bangladesh and in
/// Bangla News, T Sports in Bangladesh and in Sports. Playlists label channels in many ways (or not at all), so
/// the channel's own name and its playlist id ("SomoyTV.bd") decide where the label says too little.
///
/// "Bangla" on a playlist names the language, not the country, and the channels of both countries (and cartoons, film loops …)
/// are under it. So a channel is in Bangladesh only when its id or its name says so, never for the label alone.
/// English channels are in "English" and in their own kind too (HBO: English Movies and English).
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
  ('Bangla Movies', 'Bangla Movies', 'বাংলা মুভি'),
  ('Hindi Movies', 'Hindi Movies', 'হিন্দি মুভি'),
  ('English Movies', 'English Movies', 'ইংরেজি মুভি'),
  ('Hindi / India', 'Hindi / India', 'হিন্দি / ইন্ডিয়া'),
  ('English', 'English', 'ইংরেজি'),
  ('Music', 'Music', 'গান'),
  ('Islamic', 'Islamic', 'ইসলামিক'),
  ('Religious', 'Religious', 'ধর্মীয়'),
  ('News', 'World News', 'বিশ্বের খবর'),
  ('Documentary', 'Documentary', 'ডকুমেন্টারি'),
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
  'btv', 'btv world', 'btv news', 'btv chattogram', 'sangsad', 'atn bangla', 'atn news', 'channel i', 'ntv', 'rtv',
  'boishakhi', 'banglavision', 'ekushey', 'etv', 'desh', 'mohona', 'maasranga', 'gazi', 'gtv', 'somoy', 'somoy news',
  'independent', 'channel 71', 'ekattor', 'jamuna', 'deepto', 'bijoy', 'nagorik', 'news24', 'news 24', 'asian', 'sa',
  'channel 9', 'my', 'dbc', 'dbc news', 'bangla', 'global', 'ananda', 't sports', 'duronto', 'channel 24', 'channel s',
  'ekhon', 'ekotar', 'green', 'deshi', 'channel 1', 'channel one', 'ena', 'iqra bangla', 'peace tv bangla', 'madani bangla',
  'banglavision news', 'alpona', 'duronto kids', 'ntv europe', 'atn music', 'channel s uk', 'deshebideshe', 'doyel',
  'jonmobhumi', 'probashi news', 'ayna', 'b24c', 'bangla21', 'bangla europe', 'bayanno', 'channel 52', '52 channel',
  'boishakhi plus', 'btv national', 'btv chittagong', 'btv chottogram', 'btv ctg', 'bangladesh television',
  'bangladesh television ctg', 'channel 1 news', 'channel a1', 'channel t1', 'cnn bangla', 'e ten', 'falguni', 'gaan bangla',
  'global television', 'hernet', 'jago news 24', 'jagoroni', 'matribhumi', 'movie bangla', 'nan', 'news 21',
  'news 21 bangla', 'nexus', 'nokshi', 'panvision', 'qtv bangla', 'rajdhani', 'rtv music', 'rupashi bangla', 'rupshi bangla',
  'varendra', 'vokta', 'satv', 'ekushe', 'ekusey', 'shomoy', 'bangla vision', 'probashi', 'nrb', 'cbn usa', 'dtv usa',
  'thikana', 'tbn24', 'ibtv usa', 'canbangla', 'cb24tv', 'jhankar', 'millennium usa', 'deshe bideshe', 'jumuna', 'somoi',
  'anando', 'dipto', 'atn uk',
};
/// Bangladeshi too, but the name is too short or common to tell without a Bangla label
const _bdByLabel = {
  'n', 'g', 'r', '71', 'me', 'star news', 'voice', 'mc', 'channel 16', 'channel europe', 'ion', 'nandan', 'time television',
};
const _inNames = {
  'star jalsha', 'star jalsha movies', 'jalsha movies', 'zee bangla', 'zee bangla cinema', 'zee bangla sonar',
  'colors bangla', 'colors bangla cinema', 'sony aath', 'sun bangla', 'enterr10 bangla', 'aakash aath', 'akash aath',
  'ruposhi bangla', 'abp ananda', 'zee 24 ghanta', '24 ghanta', 'news18 bangla', 'news 18 bangla', 'republic bangla',
  'tv9 bangla', 'r plus', 'kolkata', 'calcutta news', 'dd bangla', 'sangeet bangla', 'khushboo bangla', 'aakaash aath',
  'cine jomjomat', 'dd tripura', 'headlines tripura', 'akd calcutta news', 'ctvn akd plus', 'ananda barta', 'bhi channel',
  'onkar news', 'zillarbarta news', 'zb bhakti', 'zb cartoon', 'zb cinema', 'zb music', 'jtbs classic', 'dhoom music',
  'r plus gold', 'sristi', 'jolsha movies', 'enter 10 bangla', 'enter10 bangla', 'enterr 10 bangla', 'enterr 10', 'enter 10', 'rupasi bangla',
  'akash aat', 'aakash aat', 'akash bangla', 'aakash bangla', 'aakaash bangla', 'rongeen', 'sananda', 'sanonda',
  'bangla plus', 'bangla jago', 'ktv bangla', 'news live bangla', 'nk bangla', 'orange bangla', 'sonar bangla', 'u bangla',
  'raatdin bangla', 'akhon kolkata', 'akhon kolkata plus', 'amar bangla', 'aamar bangla', 'amar bangla digital',
  'amar digital', 'mon bangla', 'b prime bangla', 'shree bangla', 'stv bangla', '6 bangla', 'boogle bangla', 'bangla hunt',
  'bangla talkies', 'bangla bhakti', 'bangla dhum', 'newstime bangla', 'news time bangla', 'rctv sangbad', 'ak bangla 24x7',
  'srk', 'rana cables', 'balurghat', 'channel dinraat', 'kolkata news', 'music fatafati', 'samay kolkata',
  'news bartaman 24x7', 'bhoomi 24x7', 'star ananda', 'dhoom music bangla', 'svf music', 'r plus news',
};
const _newsNames = {
  'btv news', 'atn news', 'somoy', 'somoy news', 'independent', 'channel 71', 'ekattor', 'jamuna', 'news24', 'news 24',
  'dbc', 'dbc news', 'channel 24', 'ekhon', 'banglavision news', 'shomoy', 'somoi', 'jumuna', '71', 'bangla jago',
  'akhon kolkata', 'nk bangla', 'raatdin bangla', 'rctv sangbad', 'ak bangla 24x7', 'abp ananda', 'zee 24 ghanta',
  '24 ghanta', 'kolkata', 'calcutta news', 'r plus', 'republic bangla', 'tv9 bangla',
};

/// short names that channels abroad use too: Bangla only from a plain local list (no "(1080p)" style tags)
const _sharedNames = {
  'ntv', 'rtv', 'etv', 'gtv', 'sa', 'my', 'asian', 'global', 'green', 'desh', 'ena', 'independent', 'news24', 'news 24',
  'channel 1', 'channel one', 'channel 9', 'channel s', 'ananda', 'bijoy', 'r plus', 'alpona',
};

/// Kolkata channels with everyday names: only when the playlist id says India ("FriendsTV.in") or the label says Bangla
const _inById = {
  'friends', 'globe', 'zodiak', 'tara', 'high news', 'maya', 'channel vision',
};

final _banglaWord = RegExp(r'bangla|bengali|kolkata|dhaka|[ঀ-৿]', caseSensitive: false);
final _tagged = RegExp(r'\((\d{3,4}p|\d{3,4}i)\)|\[(geo-blocked|not 24/7)\]', caseSensitive: false);
final _foreign = RegExp(r'(^|[^a-z])(austria|osterreich|österreich|germany|deutschland|switzerland|netherlands|belgium|france|spain|portugal|italy|greece|cyprus|turkey|turkiye|türkiye|russia|ukraine|belarus|poland|romania|moldova|bulgaria|serbia|croatia|slovenia|slovakia|czechia|czech|hungary|bosnia|kosovo|albania|macedonia|montenegro|kazakhstan|azerbaijan|georgia|armenia|mongolia|china|taiwan|hong kong|japan|korea|vietnam|thailand|indonesia|philippines|nepal|sri lanka|pakistan|iran|iraq|egypt|algeria|morocco|tunisia|nigeria|ghana|kenya|uganda|tanzania|rwanda|south africa|brazil|argentina|chile|peru|bolivia|colombia|ecuador|venezuela|mexico|panama|costa rica|guatemala|honduras|dominican|australia|newfoundland|cambodia|maldives|canada|n-tv)([^a-z]|$)', caseSensitive: false);

/// brands whose Bangla channels are Indian
final _indian = RegExp(r'(^|[^a-z])(india|indian|kolkata|calcutta|west bengal|tripura|assam|jalsha|zee|star|sony|colors|sun bangla|news live|a?akash|ruposhi|abp|24 ghanta|news ?18|dd|sangeet|khushboo|r plus|enterr ?10|tv ?9|republic|nick|sonic|pogo|disney|discovery|nat ?geo|history|cartoon network|travel ?xp|animal planet|tlc)([^a-z]|$)', caseSensitive: false);

/// well-known channels: their name counts more than the playlist's label (Travelxp is no Hindi film channel)
final _brands = [
  ('Islamic', RegExp(r"(^|[^a-z0-9])(quran|qur'an|makkah|mecca|madinah?|madani|islam|islamic|peace tv|iqra|sunnah|qtv|azan|deen)([^a-z0-9]|$)", caseSensitive: false)),
  ('Sports', RegExp(r'(^|[^a-z0-9])(star sports|sony sports|sony ten|ten [1-5]|eurosport|espn|willow|wwe|bein|t sports|ptv sports)([^a-z0-9]|$)', caseSensitive: false)),
  ('Kids', RegExp(r'(^|[^a-z0-9])(cartoon network|discovery kids|nick|nickelodeon|nick jr|sonic|pogo|disney (channel|junior|jr|xd|international)|hungama|cbeebies|boomerang|baby ?tv)([^a-z0-9]|$)', caseSensitive: false)),
  ('Documentary', RegExp(r'(^|[^a-z0-9])(discovery|nat ?geo|national geographic|animal planet|history ?tv ?18|tlc|bbc earth|love nature|travel ?xp|food ?xp|food food|fox life)([^a-z0-9]|$)', caseSensitive: false)),
  ('Movies', RegExp(r'(^|[^a-z0-9])(star gold|star movies|sony max|sony pix|zee cinema|zee action|zee bollywood|zee classic|colors cineplex|and pictures|hbo|b4u movies|movies now|mnx|mn movies|romedy now|gold ?mines?|sony wah|utv (action|movies)|(&|and) ?pictur(e|s|es)|zee boll?ywood|movieplex|b4u kadak)([^a-z0-9]|$)', caseSensitive: false)),
  ('Music', RegExp(r'(^|[^a-z0-9])(mtv|9xm|9x jalwa|b4u music|zee music|mastii|vh1)([^a-z0-9]|$)', caseSensitive: false)),
  ('News', RegExp(r'(^|[^a-z0-9])(aaj ?tak|ndtv|cnn|cnbc|al ?jazeera|republic|wion|times now|france 24|trt world|bbc (world|news)|abp news|zee news)([^a-z0-9]|$)', caseSensitive: false)),
  ('Hindi / India', RegExp(r'(^|[^a-z0-9])(star plus|star bharat|star utsav|sony (tv|sab|pal|entertainment)|zee tv|zee anmol|and tv|dangal|shemaroo tv|big magic)([^a-z0-9]|$)', caseSensitive: false)),
];

/// otherwise the label counts, and words in the name only where the label says little (first match wins)
final _byName = [
  ('Sports', RegExp(r'(^|[^a-z])(sports?|cricket|football|sony ten|ten [1-5]|eurosport|espn|willow|wwe|bein|laliga|nba|fifa)([^a-z]|$)', caseSensitive: false)),
  ('Kids', RegExp(r'(^|[^a-z])(kids?|cartoons?|cartoon network|nick|nickelodeon|sonic|pogo|disney|hungama|baby ?tv|cbeebies|junior|boomerang|toons?|duronto|tom (and|&) jerry|ben 10|dorae?mon|doreamon|motu patlu|shin ?chan|oggy|ninja hattori|pokemon|scooby|looney tunes|mr\.? ?bean|gopal bh?ar|thakumar jhuli|nut boltu|nonta fonta|bantul|tenida|lullu bhuter)([^a-z]|$)', caseSensitive: false)),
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
/// "04.ATN Bangla", "ENT | Dangal TV": the playlist's own numbers and stamps are no part of the name
final _stamp = RegExp(r'^\s*\d{2,3}\s*\.\s*|^\s*[A-Z]{2,5}\s*\|\s*');
String _plainName(String name) => name.replaceFirst(_stamp, '');

/// Hindi film channels: "Hindi" is seldom in their name
final _hindiMovies = RegExp(r'(^|[^a-z0-9])(hindi|boll?ywood|bollygold|star gold|star utsav movies|sony (max ?2?|wah)|zee (cinema|action|classic)|anmol cinema|(&|and) ?pictur(e|s|es)|b4u(?! (music|bhojpuri))|(colors|rishtey) cineplex|gold ?mines?|utv (action|movies)|all time movies|manoranjan|movieplex|dhinchaak|shubh cinema)([^a-z0-9]|$)', caseSensitive: false);
final _otherIndian = RegExp(r'(^|[^a-z])(tamil|telugu|malayalam|kannada|marathi|bhojpuri|gujarati|punjabi|odia|urdu)([^a-z]|$)', caseSensitive: false);

/// Movie channels go by language: Bangla, Hindi or English Movies; any other language, or none known, is Entertainment.
String _movieCat(String raw, String name, bool english) {
  final l = raw.toLowerCase();
  if ((l.contains('bangla') || l.contains('bengali')) && !_tagged.hasMatch(name) && !_foreign.hasMatch(name) && !name.toLowerCase().contains('hindi')) {
    return 'Bangla Movies';
  }
  if (!_otherIndian.hasMatch(name) && (_hindiMovies.hasMatch(name) || ((l.contains('hindi') || l.contains('bollywood')) && !english))) {
    return 'Hindi Movies';
  }
  return english ? 'English Movies' : 'Entertainment';
}

/// English-language channels, whatever their kind; the feeds in other languages say so in their name
final _english = RegExp(r'(^|[^a-z0-9])(english|hbo|axn|amc(?! (europe|latin))|epix|hollywood|cinemax|star movies|star world|sony pix|movies now|mnx|mn movies|mn ?(\+|plus)|romedy now|zee cafe|priv[eé]|(&|and) ?flix|colors infinity|comedy central|warner|fx|fox (movies|life|crime|news)|paramount|hallmark|starz|syfy|red ?bull|discovery(?! kids)|nat ?geo|national geographic|animal planet|tlc|love nature|bbc|cnn|cnbc|msnbc|sky news|al ?jazeera|bloomberg|euronews|france 24|dw|trt world|wion|cgtn|nhk world|abc news|cbs news|nbc news|ndtv 24x7|times now|vh1)([^a-z0-9]|$)', caseSensitive: false);
final _notEnglish = RegExp(r'(^|[^a-z])(bangla|hindi|tamil|telugu|malayalam|kannada|marathi|gujarati|punjabi|urdu|awaaz|bajar|bharat|navbharat|arab|arabic|arabiya|asharq|pashto|antena|persian|farsi|turk|t[uü]rk|brasil|deutsch|fran[cç]ais|espa[nñ]ol|en espa[nñ]ol|latino|latin america|latam|telemundo|univision|estrella|mubasher|russian|indonesia|portugu[eê]s|italia|polska|chile|colombia|mexico|argentina)([^a-z]|$)', caseSensitive: false);
final _saysEnglish = RegExp(r'(^|[^a-z])english([^a-z]|$)', caseSensitive: false);
final _englishLabel = RegExp(r'english|hollywood', caseSensitive: false);
bool _isEnglish(String raw, String type, String name, String id) {
  if (_saysEnglish.hasMatch(name)) return true;
  if (type == 'Islamic' || type == 'Religious' || _notEnglish.hasMatch(name) || _foreign.hasMatch(name)) return false;
  if (_englishLabel.hasMatch(raw)) return true;
  if (type == 'Sports') return false; // sports channels stay in Sports only
  // the country in an id is no language: Canada has Punjabi and Tamil channels
  return const {'', 'in', 'qa', 'sg', 'us', 'uk', 'ca', 'au', 'nz', 'ie'}.contains(_idCountry(id, name)) && _english.hasMatch(name);
}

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
  final inBangla = _inNames.contains(key) || ((cc == 'in' || banglaLabel) && _inById.contains(key));
  final bd = !inBangla && (_bdNames.contains(key) || (banglaLabel && _bdByLabel.contains(key)));
  final indianLabel = label.contains('kolkata') || label.contains('india') || label.contains('west bengal');
  if (!_banglaWord.hasMatch(name)) {
    // "RTV (Austria)", "NTV (Turkiye)": the same short names abroad
    if (_foreign.hasMatch(name) || (cc.isNotEmpty && !const {'in', 'uk', 'us', 'ca', 'au'}.contains(cc))) return 0;
    if (bd && cc == 'in') return 0; // News 24 of India is a Hindi channel
    if (bd && !banglaLabel && _sharedNames.contains(key) && (indianLabel || label.contains('hindi'))) return 0;
    // an unknown name: only a label for Kolkata's channels ("Indian Bangla"), or an Indian id under a Bangla label, says enough
    if (!inBangla && !bd) {
      return banglaLabel && (indianLabel || cc == 'in') && _fromLabel(label) != 'Sports' && !_tagged.hasMatch(name) ? 1 : 0;
    }
    final sure = cc == 'in' || (cc == 'uk' && key == 'channel s');
    if (!banglaLabel && !sure && _sharedNames.contains(key) && _tagged.hasMatch(name)) return 0;
  }
  if (cc == 'in' || inBangla) return 1;
  if (bd) return 2;
  return _indian.hasMatch(name) || indianLabel ? 1 : 2;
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

LiveInfo _work(String raw, String fullName, String fullId) {
  final name = _plainName(fullName);
  final id = fullId == fullName ? '' : fullId; // no id of its own
  final region = _regionOf(raw, name, id);
  var type = _fromLabel(raw);
  if (region > 0 && _newsNames.contains(_liveKey(name))) {
    type = 'News';
  } else {
    type = _match(_brands, name) ?? (_vague.contains(type) ? _match(_byName, name) : null) ?? type;
  }
  // Indian channels in every language of India
  if (region == 0 && (type.isEmpty || type == 'Entertainment') && _idCountry(id, name) == 'in') type = 'Hindi / India';
  if (region == 0) {
    final english = _isEnglish(raw, type, name, id);
    if (type == 'Movies') type = _movieCat(raw, name, english);
    if (!english || type == 'Hindi Movies' || type == 'Bangla Movies') return (region: 0, cats: [type.isEmpty ? 'Other' : type]);
    return (region: 0, cats: const {'', 'English', 'Hindi / India'}.contains(type) ? const ['English'] : [type, 'English']);
  }
  final home = region == 2 ? 'Bangladesh' : 'India Bangla';
  if (_vague.contains(type)) return (region: region, cats: [home]);
  return (region: region, cats: [home, const {'News': 'Bangla News', 'Movies': 'Bangla Movies'}[type] ?? type]);
}

/// A channel abroad with the name of a Bangla channel ("NTV (Turkiye)", "RTV (Austria)") is a channel of its own, not one
/// more copy of the Bangla one: added to the key that puts copies together. '' for every other channel.
String abroadTag(Channel c) {
  final key = _liveKey(_plainName(c.name));
  if (!(_bdNames.contains(key) || _inNames.contains(key)) || liveInfo(c).region > 0) return '';
  final cc = _idCountry(c.id, c.name);
  return '~${_foreign.firstMatch(c.name)?[2]?.toLowerCase() ?? (cc.isNotEmpty ? cc : 'abroad')}';
}

/// One channel, many copies with different labels: the copy that says the most speaks for all.
LiveInfo liveInfoOfCopies(List<Channel> copies) {
  final all = copies.map(liveInfo).toList();
  // an id that names the country ("SomoyTV.bd") is surer than a name or a label
  final sure = [
    for (final (i, x) in all.indexed)
      if (x.region > 0 && const {'bd', 'in'}.contains(_idCountry(copies[i].id, copies[i].name))) x,
  ].firstOrNull;
  final best = sure ??
      all.where((x) => x.region > 0).firstOrNull ??
      all.where((x) => !const {'Other', 'Entertainment'}.contains(x.cats.first)).firstOrNull ??
      all.where((x) => x.cats.first != 'Other').firstOrNull ??
      all.firstOrNull ??
      (region: 0, cats: const ['Other']);
  // one list says English, another only "News": it is in both
  if (best.region > 0 || best.cats.contains('English') || !all.any((x) => x.cats.contains('English'))) return best;
  return (region: 0, cats: [...best.cats, 'English']);
}

/// The hidden categories as they are now: both Bangla categories were one, "Bangla" (till 22 Dec 2026), and all
/// movies "Movies" (till 25 Dec 2026).
Set<String> currentHidden(Iterable<String> ids) => {
      for (final x in ids)
        ...switch (x) {
          'Bangla' => const ['Bangladesh', 'India Bangla'],
          'Movies' => const ['Bangla Movies', 'Hindi Movies', 'English Movies'],
          _ => [x],
        },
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
