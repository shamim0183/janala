/**
 * Audio / subtitle language order and blocked languages (#16), the same rules in every player:
 *  1. the first track whose language is earliest in the viewer's order wins;
 *  2. no match: the player's own choice stays, unless its language is blocked → the first track that isn't;
 *  3. an empty order changes nothing (Janala's old defaults stay).
 * Track languages come as "bn", "ben", "Bengali", "Bangla [ben]", "বাংলা", "Hindi (AAC 5.1)" …: `normLang` maps
 * all of them to one 3-letter code. Plain ES5-safe code (old TVs): no lookbehind, no `?.` needed at runtime.
 */

export interface LangInfo {
  code: string;
  en: string;
  bn: string;
  /** other spellings / codes seen in files */
  alias: string[];
}

/** the languages offered in Settings, most common on BDIX first */
export const LANGS: LangInfo[] = [
  { code: 'ben', en: 'Bangla', bn: 'বাংলা', alias: ['bn', 'bengali', 'bangla', 'বাংলা'] },
  { code: 'eng', en: 'English', bn: 'ইংরেজি', alias: ['en', 'english'] },
  { code: 'hin', en: 'Hindi', bn: 'হিন্দি', alias: ['hi', 'hindi', 'हिन्दी', 'हिंदी'] },
  { code: 'tam', en: 'Tamil', bn: 'তামিল', alias: ['ta', 'tamil'] },
  { code: 'tel', en: 'Telugu', bn: 'তেলুগু', alias: ['te', 'telugu'] },
  { code: 'mal', en: 'Malayalam', bn: 'মালায়ালম', alias: ['ml', 'malayalam'] },
  { code: 'kan', en: 'Kannada', bn: 'কন্নড়', alias: ['kn', 'kannada'] },
  { code: 'urd', en: 'Urdu', bn: 'উর্দু', alias: ['ur', 'urdu'] },
  { code: 'jpn', en: 'Japanese', bn: 'জাপানি', alias: ['ja', 'jp', 'japanese'] },
  { code: 'kor', en: 'Korean', bn: 'কোরিয়ান', alias: ['ko', 'korean'] },
  { code: 'zho', en: 'Chinese', bn: 'চাইনিজ', alias: ['zh', 'chi', 'chinese', 'mandarin', 'cantonese'] },
  { code: 'spa', en: 'Spanish', bn: 'স্প্যানিশ', alias: ['es', 'spanish', 'español', 'castellano', 'latino'] },
  { code: 'fra', en: 'French', bn: 'ফরাসি', alias: ['fr', 'fre', 'french', 'français'] },
  { code: 'ara', en: 'Arabic', bn: 'আরবি', alias: ['ar', 'arabic'] },
  { code: 'tur', en: 'Turkish', bn: 'তুর্কি', alias: ['tr', 'turkish'] },
  { code: 'rus', en: 'Russian', bn: 'রুশ', alias: ['ru', 'russian'] },
  { code: 'deu', en: 'German', bn: 'জার্মান', alias: ['de', 'ger', 'german', 'deutsch'] },
  { code: 'ita', en: 'Italian', bn: 'ইতালিয়ান', alias: ['it', 'italian'] },
  { code: 'por', en: 'Portuguese', bn: 'পর্তুগিজ', alias: ['pt', 'portuguese'] },
  { code: 'ind', en: 'Indonesian', bn: 'ইন্দোনেশিয়ান', alias: ['id', 'indonesian'] },
  { code: 'tha', en: 'Thai', bn: 'থাই', alias: ['th', 'thai'] },
];

const BY_KEY: Record<string, string> = {};
for (const l of LANGS) {
  BY_KEY[l.code] = l.code;
  for (const a of l.alias) BY_KEY[a.toLowerCase()] = l.code;
}

/** a track's language tag and/or label → a code from LANGS ('' = unknown) */
export function normLang(...parts: (string | undefined | null)[]): string {
  for (const p of parts) {
    if (!p) continue;
    const s = String(p).toLowerCase().trim();
    if (!s) continue;
    // exact tag: "bn", "ben", "en-US", "pt_BR"
    const tag = s.split(/[-_]/)[0];
    if (BY_KEY[s]) return BY_KEY[s];
    if (tag.length <= 3 && BY_KEY[tag]) return BY_KEY[tag];
    // words in a label: "Hindi (AAC 5.1)", "Bangla [ben]", "Track 2 - english"
    const words = s.split(/[^a-z\u0980-\u09ff\u0900-\u097f\u00c0-\u024f]+/);
    for (const w of words) if (w.length >= 4 && BY_KEY[w]) return BY_KEY[w];
    for (const w of words) if (w.length === 3 && BY_KEY[w] && BY_KEY[w] === w) return BY_KEY[w];
  }
  return '';
}

export function langName(code: string, bn: boolean): string {
  for (const l of LANGS) if (l.code === code) return bn ? l.bn : l.en;
  return code;
}

export interface LangTrack {
  id: string;
  /** language tag from the file, if any */
  lang?: string;
  label?: string;
}

/**
 * Which track to switch to, or null to leave the player's choice alone.
 * `current` = the id the player picked by itself (null = none / off).
 */
export function chooseTrack(tracks: LangTrack[], order: string[], block: string[], current: string | null): string | null {
  if (!tracks.length) return null;
  const langOf = (t: LangTrack) => normLang(t.lang, t.label);
  for (const want of order) {
    if (block.indexOf(want) >= 0) continue;
    for (const t of tracks) if (langOf(t) === want) return t.id === current ? null : t.id;
  }
  if (!block.length || current === null) return null;
  let cur: LangTrack | undefined;
  for (const t of tracks) if (t.id === current) cur = t;
  if (!cur || block.indexOf(langOf(cur)) < 0) return null;
  for (const t of tracks) if (block.indexOf(langOf(t)) < 0) return t.id;
  return null;
}

/** move `code` one place up (-1) or down (+1) in the order */
export function moveLang(order: string[], code: string, dir: -1 | 1): string[] {
  const i = order.indexOf(code);
  const j = i + dir;
  if (i < 0 || j < 0 || j >= order.length) return order.slice();
  const out = order.slice();
  out[i] = out[j];
  out[j] = code;
  return out;
}

/** keep only known codes, no repeats, nothing that is blocked */
export function cleanOrder(order: unknown, block: string[] = []): string[] {
  if (!Array.isArray(order)) return [];
  const out: string[] = [];
  for (const c of order) if (typeof c === 'string' && BY_KEY[c] === c && out.indexOf(c) < 0 && block.indexOf(c) < 0) out.push(c);
  return out;
}
