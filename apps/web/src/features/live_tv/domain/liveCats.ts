/**
 * Which Live TV categories a channel belongs to. A channel can be in two: Somoy TV is in Bangladesh and in
 * Bangla News, T Sports in Bangladesh and in Sports. Playlists label channels in many ways (or not at all), so
 * the channel's own name and its playlist id ("SomoyTV.bd") decide where the label says too little.
 *
 * "Bangla" on a playlist names the language, not the country, and the channels of both countries (and cartoons, film loops …)
 * are under it. So a channel is in Bangladesh only when its id or its name says so, never for the label alone.
 * English channels are in "English" and in their own kind too (HBO: English Movies and English).
 *
 * Same rules, names and test cases as Janala Next (live_cats.dart). No imports, so both apps' tests can use it.
 */

/** every category, in the order the chips show: [id, English, Bangla]. The ids are also what "hidden categories" stores. */
export const LIVE_CATS: [id: string, en: string, bn: string][] = [
  ['Bangladesh', 'Bangladesh', 'বাংলাদেশ'],
  ['Bangla News', 'Bangla News', 'বাংলা খবর'],
  ['India Bangla', 'India Bangla', 'ভারতীয় বাংলা'],
  ['Sports', 'Sports', 'খেলা'],
  ['Kids', 'Kids', 'কিডস'],
  ['Bangla Movies', 'Bangla Movies', 'বাংলা মুভি'],
  ['Hindi Movies', 'Hindi Movies', 'হিন্দি মুভি'],
  ['English Movies', 'English Movies', 'ইংরেজি মুভি'],
  ['Hindi / India', 'Hindi / India', 'হিন্দি / ইন্ডিয়া'],
  ['English', 'English', 'ইংরেজি'],
  ['Music', 'Music', 'গান'],
  ['Islamic', 'Islamic', 'ইসলামিক'],
  ['Religious', 'Religious', 'ধর্মীয়'],
  ['News', 'World News', 'বিশ্বের খবর'],
  ['Documentary', 'Documentary', 'ডকুমেন্টারি'],
  ['Entertainment', 'Entertainment', 'বিনোদন'],
  ['Other', 'Other', 'অন্যান্য'],
];
const ORDER = new Map(LIVE_CATS.map(([id], i) => [id, i]));
export const liveCatRank = (id: string) => ORDER.get(id) ?? 50;
export function liveCatLabel(id: string, bn: boolean): string {
  const c = LIVE_CATS[ORDER.get(id) ?? -1];
  return c ? (bn ? c[2] : c[1]) : id;
}

const names = (s: string) => new Set(s.split(','));
/** channel names without HD / 1080p / TV … */
const BD_NAMES = names(
  'btv,btv world,btv news,btv chattogram,sangsad,atn bangla,atn news,channel i,ntv,rtv,boishakhi,banglavision,ekushey,etv,desh,mohona,' +
    'maasranga,gazi,gtv,somoy,somoy news,independent,channel 71,ekattor,jamuna,deepto,bijoy,nagorik,news24,news 24,asian,sa,channel 9,' +
    'my,dbc,dbc news,bangla,global,ananda,t sports,duronto,channel 24,channel s,ekhon,ekotar,green,deshi,channel 1,channel one,ena,' +
    'iqra bangla,peace tv bangla,madani bangla,banglavision news,alpona,duronto kids,ntv europe,atn music,channel s uk,deshebideshe,doyel,jonmobhumi,probashi news,' +
    'ayna,b24c,bangla21,bangla europe,bayanno,channel 52,52 channel,boishakhi plus,btv national,btv chittagong,btv chottogram,btv ctg,' +
    'bangladesh television,bangladesh television ctg,channel 1 news,channel a1,channel t1,cnn bangla,e ten,falguni,gaan bangla,' +
    'global television,hernet,jago news 24,jagoroni,matribhumi,movie bangla,nan,news 21,news 21 bangla,nexus,nokshi,panvision,' +
    'qtv bangla,rajdhani,rtv music,rupashi bangla,rupshi bangla,varendra,vokta,satv,ekushe,ekusey,shomoy,bangla vision,' +
    'probashi,nrb,cbn usa,dtv usa,thikana,tbn24,ibtv usa,canbangla,cb24tv,jhankar,millennium usa,deshe bideshe,jumuna,somoi,anando,dipto,atn uk',
);
/** Bangladeshi too, but the name is too short or common to tell without a Bangla label */
const BD_BY_LABEL = names('n,g,r,71,me,star news,voice,mc,channel 16,channel europe,ion,nandan,time television');
const IN_NAMES = names(
  'star jalsha,star jalsha movies,jalsha movies,zee bangla,zee bangla cinema,zee bangla sonar,colors bangla,colors bangla cinema,' +
    'sony aath,sun bangla,enterr10 bangla,aakash aath,akash aath,ruposhi bangla,abp ananda,zee 24 ghanta,24 ghanta,news18 bangla,' +
    'news 18 bangla,republic bangla,tv9 bangla,r plus,kolkata,calcutta news,dd bangla,sangeet bangla,khushboo bangla,' +
    'aakaash aath,cine jomjomat,dd tripura,headlines tripura,akd calcutta news,ctvn akd plus,' +
    'ananda barta,bhi channel,onkar news,zillarbarta news,zb bhakti,zb cartoon,zb cinema,zb music,jtbs classic,dhoom music,r plus gold,sristi,' +
    'jolsha movies,enter 10 bangla,enter10 bangla,enterr 10 bangla,enterr 10,enter 10,rupasi bangla,akash aat,aakash aat,akash bangla,aakash bangla,aakaash bangla,' +
    'rongeen,sananda,sanonda,bangla plus,bangla jago,ktv bangla,news live bangla,nk bangla,orange bangla,sonar bangla,u bangla,raatdin bangla,' +
    'akhon kolkata,akhon kolkata plus,amar bangla,aamar bangla,amar bangla digital,amar digital,mon bangla,b prime bangla,shree bangla,' +
    'stv bangla,6 bangla,boogle bangla,bangla hunt,bangla talkies,bangla bhakti,bangla dhum,newstime bangla,news time bangla,rctv sangbad,' +
    'ak bangla 24x7,srk,rana cables,balurghat,channel dinraat,kolkata news,music fatafati,samay kolkata,news bartaman 24x7,bhoomi 24x7,' +
    'star ananda,dhoom music bangla,svf music,r plus news',
);
const NEWS_NAMES = names(
  'btv news,atn news,somoy,somoy news,independent,channel 71,ekattor,jamuna,news24,news 24,dbc,dbc news,channel 24,ekhon,banglavision news,' +
    'shomoy,somoi,jumuna,71,bangla jago,akhon kolkata,nk bangla,raatdin bangla,rctv sangbad,ak bangla 24x7,abp ananda,zee 24 ghanta,24 ghanta,kolkata,calcutta news,r plus,republic bangla,tv9 bangla',
);
/** short names that channels abroad use too: Bangla only from a plain local list (no "(1080p)" style tags) */
const SHARED_NAMES = names('ntv,rtv,etv,gtv,sa,my,asian,global,green,desh,ena,independent,news24,news 24,channel 1,channel one,channel 9,channel s,ananda,bijoy,r plus,alpona');

/** Kolkata channels with everyday names: only when the playlist id says India ("FriendsTV.in") or the label says Bangla */
const IN_BY_ID = names('friends,globe,zodiak,tara,high news,maya,channel vision');

const BANGLA_WORD = /bangla|bengali|kolkata|dhaka|[\u0980-\u09ff]/i;
const TAGGED = /\((\d{3,4}p|\d{3,4}i)\)|\[(geo-blocked|not 24\/7)\]/i;
const FOREIGN = /(^|[^a-z])(austria|osterreich|österreich|germany|deutschland|switzerland|netherlands|belgium|france|spain|portugal|italy|greece|cyprus|turkey|turkiye|türkiye|russia|ukraine|belarus|poland|romania|moldova|bulgaria|serbia|croatia|slovenia|slovakia|czechia|czech|hungary|bosnia|kosovo|albania|macedonia|montenegro|kazakhstan|azerbaijan|georgia|armenia|mongolia|china|taiwan|hong kong|japan|korea|vietnam|thailand|indonesia|philippines|nepal|sri lanka|pakistan|iran|iraq|egypt|algeria|morocco|tunisia|nigeria|ghana|kenya|uganda|tanzania|rwanda|south africa|brazil|argentina|chile|peru|bolivia|colombia|ecuador|venezuela|mexico|panama|costa rica|guatemala|honduras|dominican|australia|newfoundland|cambodia|maldives|canada|n-tv)([^a-z]|$)/i;
/** brands whose Bangla channels are Indian */
const INDIAN = /(^|[^a-z])(india|indian|kolkata|calcutta|west bengal|tripura|assam|jalsha|zee|star|sony|colors|sun bangla|news live|a?akash|ruposhi|abp|24 ghanta|news ?18|dd|sangeet|khushboo|r plus|enterr ?10|tv ?9|republic|nick|sonic|pogo|disney|discovery|nat ?geo|history|cartoon network|travel ?xp|animal planet|tlc)([^a-z]|$)/i;

/** well-known channels: their name counts more than the playlist's label (Travelxp is no Hindi film channel) */
const BRANDS: [string, RegExp][] = [
  ['Islamic', /(^|[^a-z0-9])(quran|qur'an|makkah|mecca|madinah?|madani|islam|islamic|peace tv|iqra|sunnah|qtv|azan|deen)([^a-z0-9]|$)/i],
  ['Sports', /(^|[^a-z0-9])(star sports|sony sports|sony ten|ten [1-5]|eurosport|espn|willow|wwe|bein|t sports|ptv sports)([^a-z0-9]|$)/i],
  ['Kids', /(^|[^a-z0-9])(cartoon network|discovery kids|nick|nickelodeon|nick jr|sonic|pogo|disney (channel|junior|jr|xd|international)|hungama|cbeebies|boomerang|baby ?tv)([^a-z0-9]|$)/i],
  ['Documentary', /(^|[^a-z0-9])(discovery|nat ?geo|national geographic|animal planet|history ?tv ?18|tlc|bbc earth|love nature|travel ?xp|food ?xp|food food|fox life)([^a-z0-9]|$)/i],
  ['Movies', /(^|[^a-z0-9])(star gold|star movies|sony max|sony pix|zee cinema|zee action|zee bollywood|zee classic|colors cineplex|and pictures|hbo|b4u movies|movies now|mnx|mn movies|romedy now|gold ?mines?|sony wah|utv (action|movies)|(&|and) ?pictur(e|s|es)|zee boll?ywood|movieplex|b4u kadak)([^a-z0-9]|$)/i],
  ['Music', /(^|[^a-z0-9])(mtv|9xm|9x jalwa|b4u music|zee music|mastii|vh1)([^a-z0-9]|$)/i],
  ['News', /(^|[^a-z0-9])(aaj ?tak|ndtv|cnn|cnbc|al ?jazeera|republic|wion|times now|france 24|trt world|bbc (world|news)|abp news|zee news)([^a-z0-9]|$)/i],
  ['Hindi / India', /(^|[^a-z0-9])(star plus|star bharat|star utsav|sony (tv|sab|pal|entertainment)|zee tv|zee anmol|and tv|dangal|shemaroo tv|big magic)([^a-z0-9]|$)/i],
];
/** otherwise the label counts, and words in the name only where the label says little (first match wins) */
const BY_NAME: [string, RegExp][] = [
  ['Sports', /(^|[^a-z])(sports?|cricket|football|sony ten|ten [1-5]|eurosport|espn|willow|wwe|bein|laliga|nba|fifa)([^a-z]|$)/i],
  ['Kids', /(^|[^a-z])(kids?|cartoons?|cartoon network|nick|nickelodeon|sonic|pogo|disney|hungama|baby ?tv|cbeebies|junior|boomerang|toons?|duronto|tom (and|&) jerry|ben 10|dorae?mon|doreamon|motu patlu|shin ?chan|oggy|ninja hattori|pokemon|scooby|looney tunes|mr\.? ?bean|gopal bh?ar|thakumar jhuli|nut boltu|nonta fonta|bantul|tenida|lullu bhuter)([^a-z]|$)/i],
  ['Music', /(^|[^a-z])(music|mtv|9x ?m|9x jalwa|zoom|mastii|vh1|sangeet)([^a-z]|$)/i],
  ['Documentary', /(^|[^a-z])(discovery|nat ?geo|national geographic|animal planet|history|tlc|bbc earth|love nature|science|travel ?xp|travel)([^a-z]|$)/i],
  ['Movies', /(^|[^a-z])(movies?|cinema|cineplex|films?|hbo|star gold|sony max|sony pix|and pictures|b4u|mnx|romedy|flix|axn)([^a-z]|$)|&pictures/i],
  ['News', /(^|[^a-z])(news|aaj ?tak|ndtv|cnn|cnbc|bbc world|al ?jazeera|republic|dw|france 24|trt world|bloomberg|wion|times now|news ?18)([^a-z]|$)/i],
  ['Hindi / India', /(^|[^a-z])(star plus|star bharat|star utsav|sony (tv|sab|pal|entertainment)|sony sab|zee tv|zee anmol|colors|and tv|dangal|shemaroo|big magic)([^a-z]|$)|&tv/i],
];

/** "04.ATN Bangla", "ENT | Dangal TV": the playlist's own numbers and stamps are no part of the name */
const plainName = (name: string) => name.replace(/^\s*\d{2,3}\s*\.\s*|^\s*[A-Z]{2,5}\s*\|\s*/, '');

/** Hindi film channels: "Hindi" is seldom in their name */
const HINDI_MOVIES = /(^|[^a-z0-9])(hindi|boll?ywood|bollygold|star gold|star utsav movies|sony (max ?2?|wah)|zee (cinema|action|classic)|anmol cinema|(&|and) ?pictur(e|s|es)|b4u(?! (music|bhojpuri))|(colors|rishtey) cineplex|gold ?mines?|utv (action|movies)|all time movies|manoranjan|movieplex|dhinchaak|shubh cinema)([^a-z0-9]|$)/i;
const OTHER_INDIAN = /(^|[^a-z])(tamil|telugu|malayalam|kannada|marathi|bhojpuri|gujarati|punjabi|odia|urdu)([^a-z]|$)/i;
/** Movie channels go by language: Bangla, Hindi or English Movies; any other language, or none known, is Entertainment. */
function movieCat(raw: string, name: string, english: boolean): string {
  if (/bangla|bengali/i.test(raw) && !TAGGED.test(name) && !FOREIGN.test(name) && !/hindi/i.test(name)) return 'Bangla Movies';
  if (!OTHER_INDIAN.test(name) && (HINDI_MOVIES.test(name) || (/hindi|bollywood/i.test(raw) && !english))) return 'Hindi Movies';
  return english ? 'English Movies' : 'Entertainment';
}

/** English-language channels, whatever their kind; the feeds in other languages say so in their name */
const ENGLISH = /(^|[^a-z0-9])(english|hbo|axn|amc(?! (europe|latin))|epix|hollywood|cinemax|star movies|star world|sony pix|movies now|mnx|mn movies|mn ?(\+|plus)|romedy now|zee cafe|priv[eé]|(&|and) ?flix|colors infinity|comedy central|warner|fx|fox (movies|life|crime|news)|paramount|hallmark|starz|syfy|red ?bull|discovery(?! kids)|nat ?geo|national geographic|animal planet|tlc|love nature|bbc|cnn|cnbc|msnbc|sky news|al ?jazeera|bloomberg|euronews|france 24|dw|trt world|wion|cgtn|nhk world|abc news|cbs news|nbc news|ndtv 24x7|times now|vh1)([^a-z0-9]|$)/i;
const NOT_ENGLISH = /(^|[^a-z])(bangla|hindi|tamil|telugu|malayalam|kannada|marathi|gujarati|punjabi|urdu|awaaz|bajar|bharat|navbharat|arab|arabic|arabiya|asharq|pashto|antena|persian|farsi|turk|t[uü]rk|brasil|deutsch|fran[cç]ais|espa[nñ]ol|en espa[nñ]ol|latino|latin america|latam|telemundo|univision|estrella|mubasher|russian|indonesia|portugu[eê]s|italia|polska|chile|colombia|mexico|argentina)([^a-z]|$)/i;
function isEnglish(raw: string, type: string, name: string, id?: string): boolean {
  if (/(^|[^a-z])english([^a-z]|$)/i.test(name)) return true;
  if (type === 'Islamic' || type === 'Religious' || NOT_ENGLISH.test(name) || FOREIGN.test(name)) return false;
  if (/english|hollywood/i.test(raw)) return true;
  if (type === 'Sports') return false; // sports channels stay in Sports only
  // the country in an id is no language: Canada has Punjabi and Tamil channels
  return /^(in|qa|sg|us|uk|ca|au|nz|ie)?$/.test(idCountry(id, name)) && ENGLISH.test(name);
}

const liveKey = (name: string) =>
  name
    .toLowerCase()
    .replace(/\([^)]*\)|\[[^\]]*\]/g, ' ')
    .replace(/[^a-z0-9]+/g, ' ')
    .replace(/\b(hd|fhd|uhd|sd|4k|live|bd|backup|server|ch\d*|tv)\b/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

/** the country in a playlist id: "SomoyTV.bd@SD" → bd ("" when the id says nothing) */
function idCountry(id: string | undefined, name: string): string {
  if (!id || id === name) return '';
  const cc = id.match(/^[^\s.]+\.([a-z]{2})(@[^@]*)?$/)?.[1] ?? '';
  return /^(tv|hd|sd|fm|io|co)$/.test(cc) ? '' : cc;
}

/** what the playlist's label says: '' = nothing useful */
function fromLabel(raw: string): string {
  const l = raw.toLowerCase();
  if (/sport|cricket|football/.test(l)) return 'Sports';
  if (/news|business|weather/.test(l)) return 'News';
  if (/movie|cinema|film/.test(l)) return 'Movies';
  if (/kid|cartoon|anim/.test(l)) return 'Kids';
  if (/hindi|india|bollywood/.test(l)) return 'Hindi / India';
  if (/english|hollywood/.test(l)) return 'English';
  if (l.includes('music')) return 'Music';
  if (/docu|science|nature|history|travel|educat|outdoor/.test(l)) return 'Documentary';
  if (/islam|quran/.test(l)) return 'Islamic';
  if (/relig|devotion|bhakti/.test(l)) return 'Religious'; // of any faith: only a name or label that says so is Islamic
  if (/entertain|general|drama|lifestyle|comedy|cultur|family|series|classic|cooking/.test(l)) return 'Entertainment';
  return '';
}
const VAGUE = new Set(['', 'Entertainment', 'English', 'Hindi / India']);

/** 2 = Bangladesh, 1 = India Bangla, 0 = not a Bangla channel */
function regionOf(raw: string, name: string, id?: string): 0 | 1 | 2 {
  const key = liveKey(name);
  const cc = idCountry(id, name);
  if (cc === 'bd') return 2;
  const label = raw.trim().toLowerCase();
  const banglaLabel = /bangla|bengali|kolkata/.test(label) || label === 'bd';
  const inBangla = IN_NAMES.has(key) || ((cc === 'in' || banglaLabel) && IN_BY_ID.has(key));
  const bd = !inBangla && (BD_NAMES.has(key) || (banglaLabel && BD_BY_LABEL.has(key)));
  const indianLabel = /kolkata|india|west bengal/.test(label);
  if (!BANGLA_WORD.test(name)) {
    // "RTV (Austria)", "NTV (Turkiye)": the same short names abroad
    if (FOREIGN.test(name) || (cc && !/^(in|uk|us|ca|au)$/.test(cc))) return 0;
    if (bd && cc === 'in') return 0; // News 24 of India is a Hindi channel
    if (bd && !banglaLabel && SHARED_NAMES.has(key) && (indianLabel || label.includes('hindi'))) return 0;
    // an unknown name: only a label for Kolkata's channels ("Indian Bangla"), or an Indian id under a Bangla label, says enough
    if (!inBangla && !bd) return banglaLabel && (indianLabel || cc === 'in') && fromLabel(label) !== 'Sports' && !TAGGED.test(name) ? 1 : 0;
    const sure = cc === 'in' || (cc === 'uk' && key === 'channel s');
    if (!banglaLabel && !sure && SHARED_NAMES.has(key) && TAGGED.test(name)) return 0;
  }
  if (cc === 'in' || inBangla) return 1;
  if (bd) return 2;
  return INDIAN.test(name) || indianLabel ? 1 : 2;
}

interface LiveInfo {
  region: 0 | 1 | 2;
  cats: string[];
}
// lists of thousands of channels are sorted and filtered again and again: each channel is worked out once
const memo = new Map<string, LiveInfo>();
export function liveInfo(c: { category?: string; name: string; id?: string }): LiveInfo {
  const k = `${c.category ?? ''}\n${c.name}\n${c.id ?? ''}`;
  let v = memo.get(k);
  if (!v) {
    if (memo.size > 20000) memo.clear();
    memo.set(k, (v = work(c.category ?? '', c.name, c.id)));
  }
  return v;
}
function work(raw: string, fullName: string, id?: string): LiveInfo {
  const name = plainName(fullName);
  if (id === fullName) id = undefined; // no id of its own
  const region = regionOf(raw, name, id);
  let type = fromLabel(raw);
  const brand = BRANDS.find(([, re]) => re.test(name))?.[0];
  if (region && NEWS_NAMES.has(liveKey(name))) type = 'News';
  else if (brand) type = brand;
  else if (VAGUE.has(type)) type = BY_NAME.find(([, re]) => re.test(name))?.[0] ?? type;
  // Indian channels in every language of India
  if (!region && (!type || type === 'Entertainment') && idCountry(id, name) === 'in') type = 'Hindi / India';
  if (!region) {
    const english = isEnglish(raw, type, name, id);
    if (type === 'Movies') type = movieCat(raw, name, english);
    if (!english || type === 'Hindi Movies' || type === 'Bangla Movies') return { region, cats: [type || 'Other'] };
    return { region, cats: !type || type === 'English' || type === 'Hindi / India' ? ['English'] : [type, 'English'] };
  }
  const home = region === 2 ? 'Bangladesh' : 'India Bangla';
  if (VAGUE.has(type)) return { region, cats: [home] };
  return { region, cats: [home, type === 'News' ? 'Bangla News' : type === 'Movies' ? 'Bangla Movies' : type] };
}

/**
 * A channel abroad with the name of a Bangla channel ("NTV (Turkiye)", "RTV (Austria)") is a channel of its own, not one
 * more copy of the Bangla one: added to the key that puts copies together. '' for every other channel.
 */
export function abroadTag(c: { category?: string; name: string; id?: string }): string {
  const key = liveKey(plainName(c.name));
  if (!(BD_NAMES.has(key) || IN_NAMES.has(key)) || liveInfo(c).region) return '';
  return '~' + (c.name.match(FOREIGN)?.[2]?.toLowerCase() || idCountry(c.id, c.name) || 'abroad');
}

/** One channel, many copies with different labels: the copy that says the most speaks for all. */
export function liveInfoOfCopies(copies: { category?: string; name: string; id?: string }[]): LiveInfo {
  const all = copies.map(liveInfo);
  // an id that names the country ("SomoyTV.bd") is surer than a name or a label
  const sure = all.find((x, i) => x.region && /^(bd|in)$/.test(idCountry(copies[i].id, copies[i].name)));
  const best = sure ?? all.find((x) => x.region) ?? all.find((x) => !/^(Other|Entertainment)$/.test(x.cats[0])) ?? all.find((x) => x.cats[0] !== 'Other') ?? all[0] ?? { region: 0, cats: ['Other'] };
  // one list says English, another only "News": it is in both
  return best.region || best.cats.includes('English') || !all.some((x) => x.cats.includes('English')) ? best : { region: 0, cats: [...best.cats, 'English'] };
}

/** The hidden categories as they are now: both Bangla categories were one, "Bangla" (till 22 Dec 2026), and all movies "Movies" (till 25 Dec 2026). */
export function currentHidden(ids: Iterable<string>): string[] {
  return [...new Set([...ids].flatMap((x) => (x === 'Bangla' ? ['Bangladesh', 'India Bangla'] : x === 'Movies' ? ['Bangla Movies', 'Hindi Movies', 'English Movies'] : [x])))];
}
/** A channel is hidden once every category it is in is hidden. */
export const isLiveHidden = (cats: string[], hidden: Set<string>) => cats.every((x) => hidden.has(x));
