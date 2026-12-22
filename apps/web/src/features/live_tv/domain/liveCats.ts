/**
 * Which Live TV categories a channel belongs to. A channel can be in two: Somoy TV is in Bangladesh and in
 * Bangla News, T Sports in Bangladesh and in Sports. Playlists label channels in many ways (or not at all), so
 * the channel's own name and its playlist id ("SomoyTV.bd") decide where the label says too little.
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
  ['Movies', 'Movies', 'মুভি'],
  ['Hindi / India', 'Hindi / India', 'হিন্দি / ইন্ডিয়া'],
  ['Music', 'Music', 'গান'],
  ['Islamic', 'Islamic', 'ইসলামিক'],
  ['Religious', 'Religious', 'ধর্মীয়'],
  ['News', 'World News', 'বিশ্বের খবর'],
  ['Documentary', 'Documentary', 'ডকুমেন্টারি'],
  ['English', 'English', 'ইংরেজি'],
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
    'iqra bangla,peace tv bangla,madani bangla,banglavision news,alpona,duronto kids,ntv europe,atn music,channel s uk,deshebideshe,doyel,jonmobhumi,probashi news',
);
const IN_NAMES = names(
  'star jalsha,star jalsha movies,jalsha movies,zee bangla,zee bangla cinema,zee bangla sonar,colors bangla,colors bangla cinema,' +
    'sony aath,sun bangla,enterr10 bangla,aakash aath,akash aath,ruposhi bangla,abp ananda,zee 24 ghanta,24 ghanta,news18 bangla,' +
    'news 18 bangla,republic bangla,tv9 bangla,r plus,kolkata,calcutta news,dd bangla,sangeet bangla,khushboo bangla,' +
    'aakaash aath,cine jomjomat,dd tripura,headlines tripura,akd calcutta news,ctvn akd plus,' +
    'ananda barta,bhi channel,onkar news,zillarbarta news,zb bhakti,zb cartoon,zb cinema,zb music,jtbs classic,dhoom music,r plus gold,sristi',
);
const NEWS_NAMES = names(
  'btv news,atn news,somoy,somoy news,independent,channel 71,ekattor,jamuna,news24,news 24,dbc,dbc news,channel 24,ekhon,banglavision news,' +
    'abp ananda,zee 24 ghanta,24 ghanta,kolkata,calcutta news,r plus,republic bangla,tv9 bangla',
);
/** short names that channels abroad use too: Bangla only from a plain local list (no "(1080p)" style tags) */
const SHARED_NAMES = names('ntv,rtv,etv,gtv,sa,my,asian,global,green,desh,ena,independent,news24,news 24,channel 1,channel one,channel 9,channel s,ananda,bijoy,r plus,alpona');

/** Kolkata channels with everyday names: only when the playlist id says India ("FriendsTV.in") */
const IN_BY_ID = names('friends,globe,zodiak,tara,high news');

const BANGLA_WORD = /bangla|bengali|kolkata|dhaka|বাংলা/i;
const TAGGED = /\((\d{3,4}p|\d{3,4}i)\)|\[(geo-blocked|not 24\/7)\]/i;
const FOREIGN = /(^|[^a-z])(austria|osterreich|österreich|germany|deutschland|switzerland|netherlands|belgium|france|spain|portugal|italy|greece|cyprus|turkey|turkiye|türkiye|russia|ukraine|belarus|poland|romania|moldova|bulgaria|serbia|croatia|slovenia|slovakia|czechia|czech|hungary|bosnia|kosovo|albania|macedonia|montenegro|kazakhstan|azerbaijan|georgia|armenia|mongolia|china|taiwan|hong kong|japan|korea|vietnam|thailand|indonesia|philippines|nepal|sri lanka|pakistan|iran|iraq|egypt|algeria|morocco|tunisia|nigeria|ghana|kenya|uganda|tanzania|rwanda|south africa|brazil|argentina|chile|peru|bolivia|colombia|ecuador|venezuela|mexico|panama|costa rica|guatemala|honduras|dominican|australia|newfoundland)([^a-z]|$)/i;
/** brands whose Bangla channels are Indian */
const INDIAN = /(^|[^a-z])(india|indian|kolkata|calcutta|west bengal|tripura|assam|jalsha|zee|star|sony|colors|sun bangla|a?akash|ruposhi|abp|24 ghanta|news ?18|dd|sangeet|khushboo|r plus|enterr ?10|tv ?9|republic|nick|sonic|pogo|disney|discovery|nat ?geo|history|cartoon network|travel ?xp|animal planet|tlc)([^a-z]|$)/i;

/** well-known channels: their name counts more than the playlist's label (Travelxp is no Hindi film channel) */
const BRANDS: [string, RegExp][] = [
  ['Islamic', /(^|[^a-z0-9])(quran|qur'an|makkah|mecca|madinah?|madani|islam|islamic|peace tv|iqra|sunnah|qtv|azan|deen)([^a-z0-9]|$)/i],
  ['Sports', /(^|[^a-z0-9])(star sports|sony sports|sony ten|ten [1-5]|eurosport|espn|willow|wwe|bein|t sports|ptv sports)([^a-z0-9]|$)/i],
  ['Kids', /(^|[^a-z0-9])(cartoon network|discovery kids|nick|nickelodeon|nick jr|sonic|pogo|disney (channel|junior|jr|xd|international)|hungama|cbeebies|boomerang|baby ?tv)([^a-z0-9]|$)/i],
  ['Documentary', /(^|[^a-z0-9])(discovery|nat ?geo|national geographic|animal planet|history ?tv ?18|tlc|bbc earth|love nature|travel ?xp|food ?xp|food food|fox life)([^a-z0-9]|$)/i],
  ['Movies', /(^|[^a-z0-9])(star gold|star movies|sony max|sony pix|zee cinema|zee action|zee bollywood|zee classic|colors cineplex|and pictures|hbo|b4u movies|movies now|mnx|romedy now)([^a-z0-9]|$)/i],
  ['Music', /(^|[^a-z0-9])(mtv|9xm|9x jalwa|b4u music|zee music|mastii|vh1)([^a-z0-9]|$)/i],
  ['News', /(^|[^a-z0-9])(aaj ?tak|ndtv|cnn|cnbc|al ?jazeera|republic|wion|times now|france 24|trt world|bbc (world|news)|abp news|zee news)([^a-z0-9]|$)/i],
  ['Hindi / India', /(^|[^a-z0-9])(star plus|star bharat|star utsav|sony (tv|sab|pal|entertainment)|zee tv|zee anmol|and tv|dangal|shemaroo tv|big magic)([^a-z0-9]|$)/i],
];
/** otherwise the label counts, and words in the name only where the label says little (first match wins) */
const BY_NAME: [string, RegExp][] = [
  ['Sports', /(^|[^a-z])(sports?|cricket|football|sony ten|ten [1-5]|eurosport|espn|willow|wwe|bein|laliga|nba|fifa)([^a-z]|$)/i],
  ['Kids', /(^|[^a-z])(kids?|cartoons?|cartoon network|nick|nickelodeon|sonic|pogo|disney|hungama|baby ?tv|cbeebies|junior|boomerang|toons?|duronto)([^a-z]|$)/i],
  ['Music', /(^|[^a-z])(music|mtv|9x ?m|9x jalwa|zoom|mastii|vh1|sangeet)([^a-z]|$)/i],
  ['Documentary', /(^|[^a-z])(discovery|nat ?geo|national geographic|animal planet|history|tlc|bbc earth|love nature|science|travel ?xp|travel)([^a-z]|$)/i],
  ['Movies', /(^|[^a-z])(movies?|cinema|cineplex|films?|hbo|star gold|sony max|sony pix|and pictures|b4u|mnx|romedy|flix|axn)([^a-z]|$)|&pictures/i],
  ['News', /(^|[^a-z])(news|aaj ?tak|ndtv|cnn|cnbc|bbc world|al ?jazeera|republic|dw|france 24|trt world|bloomberg|wion|times now|news ?18)([^a-z]|$)/i],
  ['Hindi / India', /(^|[^a-z])(star plus|star bharat|star utsav|sony (tv|sab|pal|entertainment)|sony sab|zee tv|zee anmol|colors|and tv|dangal|shemaroo|big magic)([^a-z]|$)|&tv/i],
];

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
  const known = BD_NAMES.has(key) || IN_NAMES.has(key) || (cc === 'in' && IN_BY_ID.has(key));
  if (!BANGLA_WORD.test(name)) {
    // "RTV (Austria)", "NTV (Turkiye)": the same short names abroad
    if (FOREIGN.test(name) || (cc && !/^(in|uk|us|ca|au)$/.test(cc))) return 0;
    if (cc === 'in' && BD_NAMES.has(key)) return 0; // News 24 of India is a Hindi channel
    // a playlist can call far too much "Bangla" (Dutch "RTV …"): a tagged, unknown name needs more than the label
    if (!known && (!banglaLabel || fromLabel(label) === 'Sports' || TAGGED.test(name))) return 0;
    const sure = cc === 'in' || (cc === 'uk' && key === 'channel s');
    if (!banglaLabel && !sure && SHARED_NAMES.has(key) && TAGGED.test(name)) return 0;
  }
  if (cc === 'in' || IN_NAMES.has(key)) return 1;
  if (BD_NAMES.has(key)) return 2;
  return INDIAN.test(name) || /kolkata|india|west bengal/.test(label) ? 1 : 2;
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
function work(raw: string, name: string, id?: string): LiveInfo {
  const region = regionOf(raw, name, id);
  let type = fromLabel(raw);
  const brand = BRANDS.find(([, re]) => re.test(name))?.[0];
  if (region && NEWS_NAMES.has(liveKey(name))) type = 'News';
  else if (brand) type = brand;
  else if (VAGUE.has(type)) type = BY_NAME.find(([, re]) => re.test(name))?.[0] ?? type;
  // Indian channels in every language of India
  if (!region && (!type || type === 'Entertainment') && idCountry(id, name) === 'in') type = 'Hindi / India';
  if (!region) return { region, cats: [type || 'Other'] };
  const home = region === 2 ? 'Bangladesh' : 'India Bangla';
  if (VAGUE.has(type)) return { region, cats: [home] };
  return { region, cats: [home, type === 'News' ? 'Bangla News' : type] };
}

/**
 * A channel abroad with the name of a Bangla channel ("NTV (Turkiye)", "RTV (Austria)") is a channel of its own, not one
 * more copy of the Bangla one: added to the key that puts copies together. '' for every other channel.
 */
export function abroadTag(c: { category?: string; name: string; id?: string }): string {
  const key = liveKey(c.name);
  if (!(BD_NAMES.has(key) || IN_NAMES.has(key)) || liveInfo(c).region) return '';
  return '~' + (c.name.match(FOREIGN)?.[2]?.toLowerCase() || idCountry(c.id, c.name) || 'abroad');
}

/** One channel, many copies with different labels: the copy that says the most speaks for all. */
export function liveInfoOfCopies(copies: { category?: string; name: string; id?: string }[]): LiveInfo {
  const all = copies.map(liveInfo);
  return all.find((x) => x.region) ?? all.find((x) => x.cats[0] !== 'Other') ?? all[0] ?? { region: 0, cats: ['Other'] };
}

/** The hidden categories as they are now: before 22 Dec 2026 both Bangla categories were one, "Bangla". */
export function currentHidden(ids: Iterable<string>): string[] {
  return [...new Set([...ids].flatMap((x) => (x === 'Bangla' ? ['Bangladesh', 'India Bangla'] : [x])))];
}
/** A channel is hidden once every category it is in is hidden. */
export const isLiveHidden = (cats: string[], hidden: Set<string>) => cats.every((x) => hidden.has(x));
