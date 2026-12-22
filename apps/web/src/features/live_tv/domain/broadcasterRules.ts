/**
 * Pure TypeScript domain rules for Live TV channel categorization, verified South Asia
 * broadcaster matching, and one-channel-per-live-slot conflict resolution.
 *
 * Clean Architecture rule: ZERO React, DOM, or network imports.
 */
import type { Channel } from '@janala/core';
import type { FootballMatch } from '../../../lib/directory';

export const LEAGUE_CHANS: Record<string, string[]> = {
  'eng.1': ['star sports select 1', 'star sports select 2', 'star sports select', 'star sports 1', 'bein sports', 't sports'],
  'uefa.champions': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'uefa.europa': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'esp.1': ['t sports', 'sports 18', 'bein sports', 'sony sports', 'star sports'],
  'ita.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'ger.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'fra.1': ['bein sports', 'sports 18', 'sony sports', 't sports', 'star sports'],
  cricket: ['t sports', 'gazi tv', 'gtv', 'star sports 1', 'star sports 2', 'star sports', 'sony sports', 'ptv sports', 'a sports', 'willow'],
};

export function normalizeChannelName(name: string): string {
  return name.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
}

export function canonicalChannelKey(name: string): string {
  return normalizeChannelName(name)
    .replace(/\b(hd|fhd|uhd|sd|4k|live|bd|backup|server|ch\d*)\b/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

export function isUnbroadcastDomestic(m: FootballMatch): boolean {
  if (m.code !== 'cricket') return false;
  const text = normalizeChannelName(`${m.league} ${m.home} ${m.away}`);
  return /\b(csa 4 day|logan cup|plunket shield|sheffield shield|ranji trophy|duleep trophy|vijay hazare|syed mushtaq|quaid e azam|county championship|one day cup|ford trophy|super smash|marsh cup)\b/.test(text);
}

export function keywordsForMatch(m: FootballMatch): string[] {
  if (m.code !== 'cricket') {
    return LEAGUE_CHANS[m.code] ?? [];
  }
  if (isUnbroadcastDomestic(m)) return [];
  const text = normalizeChannelName(`${m.league} ${m.home} ${m.away}`);
  if (/\b(ban|bangladesh|bpl|asia cup)\b/.test(text)) {
    return ['t sports', 'gazi tv', 'gtv'];
  }
  if (/\b(ilt20|international league t20)\b/.test(text)) {
    return ['zee cinema', 'zee tv', 'and pictures', 'zee action', 'zee anmol cinema'];
  }
  if (/\b(ispl|indian street premier|street premier|chs|mam)\b/.test(text)) {
    return ['t sports', 'sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1'];
  }
  if (/\b(pak|pakistan|psl)\b/.test(text)) {
    return ['ptv sports', 'a sports', 't sports', 'sony sports ten 5'];
  }
  if (/\b(england|eng|south africa|sa w|sa|sri lanka|sl|west indies|wi|zimbabwe|zim|ireland|ire)\b/.test(text)) {
    return ['sony sports ten 5', 'sony ten 5', 'sony sports 5', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 2', 'sony ten 2', 'sony sports', 'supersport'];
  }
  if (/\b(australia|aus|new zealand|nz|india|ind|ipl|bbl|big bash|icc|world cup|champions trophy|ashes|wpl)\b/.test(text)) {
    return ['star sports 1', 'star sports 2', 'star sports select 1', 'star sports select 2', 'star sports', 'willow'];
  }
  return [];
}

/** Picture quality from a channel's name: 4 = 4K, 3 = Full HD / 1080, 2 = HD / 720 (or unknown), 1 = SD / 576 / 480 / 360. */
export function channelQuality(name: string): number {
  const n = name.toLowerCase();
  if (/\b(4k|uhd|2160p?)\b/.test(n)) return 4;
  if (/\b(fhd|full ?hd|1080[pi]?)\b/.test(n)) return 3;
  if (/\b(sd|576[pi]?|480[pi]?|360[pi]?|240[pi]?|low)\b/.test(n)) return 1;
  return 2;
}

export function isLocalIspChannelUrl(url: string): boolean {
  try {
    const host = new URL(url).hostname.toLowerCase();
    if (!host) return false;
    if (host.endsWith('.bd') || host.endsWith('.local')) return true;
    return /^\d{1,3}(\.\d{1,3}){3}$/.test(host);
  } catch {
    return false;
  }
}

export function channelHostLabel(url: string): string {
  try {
    return new URL(url).hostname;
  } catch {
    return '';
  }
}

/** Bangladeshi and Kolkata Bangla channels (name without HD / 1080p / TV …) */
const BANGLA_NAMES = new Set(
  ('btv,btv world,btv news,btv chattogram,sangsad,atn bangla,atn news,channel i,ntv,rtv,boishakhi,banglavision,ekushey,etv,desh,mohona,' +
    'maasranga,gazi,gtv,somoy,somoy news,independent,channel 71,ekattor,jamuna,deepto,bijoy,nagorik,news24,news 24,asian,sa,channel 9,' +
    'my,dbc news,bangla,global,ananda,t sports,duronto,channel 24,channel s,ekhon,ekotar,green,deshi,star jalsha,jalsha movies,zee bangla,' +
    'zee bangla cinema,colors bangla,sony aath,sun bangla,enterr10 bangla,aakash aath,ruposhi bangla,abp ananda,zee 24 ghanta,news18 bangla,' +
    'r plus,kolkata tv,calcutta news,dd bangla,sangeet bangla,khushboo bangla,channel 1,channel one,ena,iqra bangla,peace tv bangla,' +
    'madani bangla,banglavision news,alpona,sangeet bangla,duronto kids,ntv europe,atn music,channel s uk')
    .split(','),
);

/**
 * Category for a channel. A playlist can label far too much "Bangla" (one Samsung user saw Dutch and Chilean
 * "RTV …" channels there): an iptv-org-style name ("… (1080p)") that is no known Bangla channel and says
 * nothing Bangla goes to Other instead. Channels from local ISP lists (no such tags) keep their label.
 */
export function cleanLiveCategory(raw?: string, name?: string): string {
  const cat = cleanLiveCategoryRaw(raw);
  if (cat !== 'Bangla' || !name || BANGLA_WORD.test(name)) return cat;
  if (FOREIGN.test(name)) return 'Other'; // "RTV (Austria)", "NTV (Turkiye)": the same short names abroad
  if (!TAGGED.test(name)) return cat;
  return BANGLA_NAMES.has(banglaKey(name)) ? cat : 'Other';
}

const BANGLA_WORD = /bangla|bengali|kolkata|bangladesh|dhaka|বাংলা/i;
const TAGGED = /\((\d{3,4}p|\d{3,4}i)\)|\[(geo-blocked|not 24\/7)\]/i;
const FOREIGN = /(^|[^a-z])(austria|osterreich|österreich|germany|deutschland|switzerland|netherlands|belgium|france|spain|portugal|italy|greece|cyprus|turkey|turkiye|türkiye|russia|ukraine|belarus|poland|romania|moldova|bulgaria|serbia|croatia|slovenia|slovakia|czechia|czech|hungary|bosnia|kosovo|albania|macedonia|montenegro|kazakhstan|azerbaijan|georgia|armenia|mongolia|china|taiwan|hong kong|japan|korea|vietnam|thailand|indonesia|philippines|nepal|sri lanka|pakistan|iran|iraq|egypt|algeria|morocco|tunisia|nigeria|ghana|kenya|uganda|tanzania|rwanda|south africa|brazil|argentina|chile|peru|bolivia|colombia|ecuador|venezuela|mexico|panama|costa rica|guatemala|honduras|dominican|australia|newfoundland)([^a-z]|$)/i;
/** short names that channels abroad use too: Bangla only from a plain local list (no "(1080p)" style tags) */
const SHARED_NAMES = new Set('ntv,rtv,etv,gtv,sa,my,asian,global,green,desh,ena,independent,news24,news 24,channel 1,channel one,channel 9,channel s,ananda,bijoy,r plus,alpona'.split(','));
const banglaKey = (name: string) =>
  canonicalChannelKey(name.replace(/\([^)]*\)|\[[^\]]*\]/g, ' ')).replace(/\b(tv|channel tv)\b/g, ' ').replace(/\s+/g, ' ').trim();

/** Bangla channels and Bangla news, whatever category their playlist gives them (Somoy TV is often under "News") */
export function isBanglaChannel(category: string | undefined, name: string): boolean {
  if (cleanLiveCategory(category, name) === 'Bangla' || BANGLA_WORD.test(name)) return true;
  if (FOREIGN.test(name)) return false;
  const key = banglaKey(name);
  return BANGLA_NAMES.has(key) && !(SHARED_NAMES.has(key) && TAGGED.test(name));
}

function cleanLiveCategoryRaw(raw?: string): string {
  const l = (raw ?? '').toLowerCase().trim();
  if (!l || l === 'undefined' || l === 'uncategorized' || l === 'unknown') return 'Other';
  if (l.includes('sport') || l.includes('cricket') || l.includes('football')) return 'Sports';
  if (l.includes('bangla') || l === 'bd' || l.includes('bengali')) return 'Bangla';
  if (l.includes('news')) return 'News';
  if (l.includes('movie') || l.includes('cinema') || l.includes('film')) return 'Movies';
  if (l.includes('kid') || l.includes('cartoon') || l.includes('anim')) return 'Kids';
  if (l.includes('hindi') || l.includes('india') || l.includes('bollywood')) return 'Hindi / India';
  if (l.includes('english') || l.includes('hollywood')) return 'English';
  if (l.includes('music')) return 'Music';
  if (l.includes('docu') || l.includes('science') || l.includes('nature') || l.includes('history')) return 'Documentary';
  if (l.includes('islam') || l.includes('relig') || l.includes('quran')) return 'Islamic';
  if (l.includes('entertain') || l.includes('general') || l.includes('drama') || l.includes('lifestyle')) return 'Entertainment';
  return 'Other';
}

export function pickMatchCandidates(m: FootballMatch, channels: Channel[], limit = 12): Channel[] {
  const prefs = keywordsForMatch(m);
  if (!prefs.length) return [];
  const scored: { c: Channel; s: number }[] = [];
  const seen = new Set<string>();
  for (let i = 0; i < channels.length; i++) {
    const c = channels[i];
    if (seen.has(c.id)) continue;
    seen.add(c.id);
    const norm = normalizeChannelName(c.name);
    const padded = ` ${norm} `;
    const kwRank = prefs.findIndex((kw) => padded.includes(` ${kw} `));
    if (kwRank < 0) continue;
    const localBonus = isLocalIspChannelUrl(c.url) ? 1000 : 0;
    const kwScore = 300 - kwRank * 20;
    const orderBonus = Math.max(0, 50 - Math.floor(i / 200));
    scored.push({ c, s: localBonus + kwScore + orderBonus });
  }
  scored.sort((a, b) => b.s - a.s);
  return scored.slice(0, limit).map((x) => x.c);
}

/**
 * Assigns at most ONE physical TV channel per live match so the same channel
 * (e.g. T-SPORTS-HD) can never appear on two simultaneous live matches.
 */
export function assignExclusiveChannels(
  liveMatches: FootballMatch[],
  activeCandidatesByMatch: Map<string, Channel[]>,
): Record<string, Channel | null> {
  const assigned: Record<string, Channel | null> = {};
  const usedKeys = new Set<string>();
  for (const m of liveMatches) {
    const activeCands = activeCandidatesByMatch.get(m.id) ?? [];
    let picked: Channel | null = null;
    for (const c of activeCands) {
      const key = canonicalChannelKey(c.name);
      if (!key || !usedKeys.has(key)) {
        picked = c;
        if (key) usedKeys.add(key);
        break;
      }
    }
    assigned[m.id] = picked;
  }
  return assigned;
}
