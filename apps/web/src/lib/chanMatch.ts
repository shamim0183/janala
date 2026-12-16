/**
 * Forgiving channel search: typed or spoken, English or Bangla, a little misheard.
 * "duranto", "দুরন্ত টিভি", "duronto tv" all find "Duronto TV".
 */

// Bangla letters → rough Latin sounds (enough to compare names, not a real transliteration)
const BN: Record<string, string> = {
  'অ': 'o', 'আ': 'a', 'ই': 'i', 'ঈ': 'i', 'উ': 'u', 'ঊ': 'u', 'ঋ': 'ri', 'এ': 'e', 'ঐ': 'oi', 'ও': 'o', 'ঔ': 'ou',
  'া': 'a', 'ি': 'i', 'ী': 'i', 'ু': 'u', 'ূ': 'u', 'ৃ': 'ri', 'ে': 'e', 'ৈ': 'oi', 'ো': 'o', 'ৌ': 'ou',
  'ক': 'k', 'খ': 'kh', 'গ': 'g', 'ঘ': 'gh', 'ঙ': 'ng', 'চ': 'ch', 'ছ': 'ch', 'জ': 'j', 'ঝ': 'jh', 'ঞ': 'n',
  'ট': 't', 'ঠ': 'th', 'ড': 'd', 'ঢ': 'dh', 'ণ': 'n', 'ত': 't', 'থ': 'th', 'দ': 'd', 'ধ': 'dh', 'ন': 'n',
  'প': 'p', 'ফ': 'f', 'ব': 'b', 'ভ': 'v', 'ম': 'm', 'য': 'j', 'র': 'r', 'ল': 'l', 'শ': 'sh', 'ষ': 'sh', 'স': 's', 'হ': 'h',
  'ড়': 'r', 'ঢ়': 'r', 'য়': 'y', 'ৎ': 't', 'ং': 'ng', 'ঃ': 'h', 'ঁ': '', '্': '',
  '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4', '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9',
};
// spoken words that stand for letters or common name parts
const WORDS: Record<string, string> = {
  'টিভি': 'tv', 'tivi': 'tv', 'tee vee': 'tv', 'চ্যানেল': 'channel', 'নিউজ': 'news', 'news': 'news',
  'স্পোর্টস': 'sports', 'মুভি': 'movie', 'মিউজিক': 'music', 'কার্টুন': 'cartoon', 'বাংলা': 'bangla', 'জি': 'zee', 'স্টার': 'star', 'সনি': 'sony',
};

export function latin(s: string): string {
  let t = s.toLowerCase();
  for (const [w, r] of Object.entries(WORDS)) t = t.split(w).join(r);
  let out = '';
  for (const ch of t) out += BN[ch] ?? ch;
  return out.replace(/&/g, ' and ').replace(/[^a-z0-9 ]+/g, ' ').replace(/\s+/g, ' ').trim();
}

/** sound skeleton: drop vowels, merge letters that sound alike (v/b/bh, ph/f, z/j, c/k/q, sh/s, th/t …) */
function skel(s: string): string {
  return s
    .replace(/ph/g, 'f').replace(/bh|v|w/g, 'b').replace(/kh|q|c(?!h)/g, 'k').replace(/gh/g, 'g')
    .replace(/ch/g, 'c').replace(/jh|z/g, 'j').replace(/sh/g, 's').replace(/th/g, 't').replace(/dh/g, 'd')
    .replace(/[aeiouy ]/g, '').replace(/(.)\1+/g, '$1');
}

function dist(a: string, b: string): number {
  if (Math.abs(a.length - b.length) > 3) return 9;
  const d = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    let prev = d[0];
    d[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const tmp = d[j];
      d[j] = Math.min(d[j] + 1, d[j - 1] + 1, prev + (a[i - 1] === b[j - 1] ? 0 : 1));
      prev = tmp;
    }
  }
  return d[b.length];
}

/** a channel name worked out once (latin form, words, sound skeletons). Lists are thousands long and
 *  searched on every key press, so this is cached per name (same as Janala Next). */
interface Prepped {
  n: string;
  sk: string;
  tok: string[];
  tokSk: string[];
}
const names = new Map<string, Prepped>();
function prepName(name: string): Prepped {
  const hit = names.get(name);
  if (hit) return hit;
  if (names.size > 30000) names.clear(); // a new playlist set: start over instead of growing forever
  const n = latin(name);
  const tok = n.split(' ');
  const p = { n, sk: skel(n), tok, tokSk: tok.map(skel) };
  names.set(name, p);
  return p;
}
interface Query {
  q: string;
  sk: string;
  words: string[];
  wordSk: string[];
}
function prepQuery(q: string): Query {
  const words = q.split(' ').filter((w) => w.length > 0);
  return { q, sk: skel(q), words, wordSk: words.map(skel) };
}

function scoreP(nm: Prepped, Q: Query): number {
  const { q } = Q;
  const { n } = nm;
  if (n === q) return 100;
  if (n.startsWith(q)) return 90;
  if (n.includes(q)) return 80;
  let total = 0;
  for (let i = 0; i < Q.words.length; i++) {
    const w = Q.words[i];
    const sw = Q.wordSk[i];
    let best = 0;
    for (let k = 0; k < nm.tok.length; k++) {
      const t = nm.tok[k];
      if (t.startsWith(w)) best = Math.max(best, 10);
      else if (sw && nm.tokSk[k].startsWith(sw)) best = Math.max(best, 8);
      else if (w.length >= 4 && dist(w, t.slice(0, w.length + 1)) <= (w.length >= 7 ? 2 : 1)) best = Math.max(best, 6);
      else if (sw.length >= 3 && dist(sw, nm.tokSk[k]) <= 1) best = Math.max(best, 5);
    }
    if (!best && w.length > 2) return 0; // every real word has to match something
    total += best;
  }
  // whole names said without spaces ("durontotv")
  if (!total) {
    const a = Q.sk, b = nm.sk;
    if (a.length >= 3 && (b.includes(a) || dist(a, b.slice(0, a.length)) <= 1)) return 40;
  }
  return total ? 20 + total : 0;
}

/** 0 = no match; higher = better. */
export function score(name: string, query: string): number {
  const q = latin(query);
  if (!q) return 0;
  return scoreP(prepName(name), prepQuery(q));
}

/** best-first channels for any of the heard alternatives */
export function search<T extends { name: string }>(items: T[], queries: string[]): T[] {
  const qs = queries.map((q) => q.trim()).filter(Boolean);
  if (!qs.length) return items;
  const prepared = qs.map(latin).filter(Boolean).map(prepQuery);
  if (!prepared.length) return [];
  const scored: { c: T; s: number }[] = [];
  for (const c of items) {
    const nm = prepName(c.name);
    let s = 0;
    for (const Q of prepared) s = Math.max(s, scoreP(nm, Q));
    if (s) scored.push({ c, s });
  }
  return scored.sort((a, b) => b.s - a.s).map((x) => x.c);
}
