/**
 * Search by actor / director (#148). Names come from the details already known for a title
 * (cast, director) and from an online filmography; only titles on the viewer's own servers are shown.
 */
import type { Title } from './catalog';
import { norm, skeleton } from './search';

/** a film or series of a person, from an online filmography */
export interface Work {
  title: string;
  year?: number;
  imdbId?: string;
  type?: 'movie' | 'series';
}

/** does the typed text mean this person? "rukh khan" → Shah Rukh Khan; Bangla spelling by its sound */
export function isPerson(q: string, name: string): boolean {
  const nq = norm(q);
  const nn = norm(name);
  if (nq.length < 3 || !nn) return false;
  if (nq === nn) return true;
  const words = nn.split(' ');
  if (nq.length >= 4 && nq.split(' ').every((w) => words.includes(w))) return true;
  // another script or spelling ("শাহরুখ খান", "Shahrukh Khan"): the same consonants, full name only
  const sq = skeleton(q);
  return sq.length >= 4 && sq === skeleton(name);
}

/** titles whose known cast / director matches, and that person's name as written there */
export function peopleInCatalog(catalog: Title[], q: string): { name?: string; titles: Title[] } {
  const titles: Title[] = [];
  const count = new Map<string, number>();
  if (norm(q).length < 3) return { titles };
  const known = new Map<string, boolean>(); // a name is compared once, not once per film
  for (const t of catalog) {
    let hit = false;
    for (const n of [...(t.meta?.cast ?? []), ...(t.meta?.director ?? [])]) {
      let ok = known.get(n);
      if (ok === undefined) known.set(n, (ok = isPerson(q, n)));
      if (ok) {
        hit = true;
        count.set(n, (count.get(n) ?? 0) + 1);
      }
    }
    if (hit) titles.push(t);
  }
  const name = [...count].sort((a, b) => b[1] - a[1])[0]?.[0];
  return { name, titles };
}

/** the titles on the viewer's servers that are in this filmography (same IMDb id, or same name and year) */
export function worksInCatalog(catalog: Title[], works: Work[]): Title[] {
  const ids = new Set<string>();
  const byName = new Map<string, Work[]>();
  for (const w of works) {
    if (w.imdbId) ids.add(w.imdbId);
    const n = norm(w.title);
    if (n) byName.set(n, [...(byName.get(n) ?? []), w]);
  }
  return catalog.filter((t) => {
    if (t.meta?.imdbId) return ids.has(t.meta.imdbId);
    return (byName.get(norm(t.title)) ?? []).some(
      (w) => (!w.type || w.type === (t.type === 'series' ? 'series' : 'movie')) && (t.year && w.year ? Math.abs(t.year - w.year) <= 1 : norm(t.title).length >= 5),
    );
  });
}

/** one list: titles named like the query, then the person's titles (newest first), then the looser matches */
export function mergePeople(q: string, results: Title[], people: Title[]): Title[] {
  if (!people.length) return results;
  const nq = norm(q);
  const seen = new Set<string>();
  const out: Title[] = [];
  const add = (l: Title[]) => {
    for (const t of l) if (!seen.has(t.key)) seen.add(t.key), out.push(t);
  };
  add(results.filter((t) => norm(t.title).includes(nq) || (t.meta?.title ? norm(t.meta.title).includes(nq) : false)));
  add([...people].sort((a, b) => (b.year ?? 0) - (a.year ?? 0)));
  add(results);
  return out;
}

/** which works to look at to be sure the text is a person: not the ones that only have it in their title */
export function worksToCheck(q: string, works: Work[], max = 4): Work[] {
  const nq = norm(q);
  return works.filter((w) => w.imdbId && !norm(w.title).includes(nq)).slice(0, max);
}

/** the person's name when at least half of the checked works (two or more) really have them, else null.
 *  "khan" or "avatar" also bring back films online, but not one person's films. */
export function confirmPerson(q: string, credits: string[][]): string | null {
  const count = new Map<string, number>();
  for (const names of credits) for (const n of new Set(names)) if (isPerson(q, n)) count.set(n, (count.get(n) ?? 0) + 1);
  const best = [...count].sort((a, b) => b[1] - a[1])[0];
  return best && best[1] >= Math.max(Math.min(2, credits.length), credits.length / 2) ? best[0] : null;
}

/** the usual spelling of a name, seen in the titles that came back: "shahrukh khan" → "shah rukh khan"
 *  (from "Up Close and Personal with Shah Rukh Khan"); null when there is none */
export function respell(q: string, works: Work[]): string | null {
  const nq = norm(q);
  const sq = skeleton(q);
  if (sq.length < 4) return null;
  for (const w of works) {
    const words = norm(w.title).split(' ');
    for (let n = 2; n <= 4; n++)
      for (let i = 0; i + n <= words.length; i++) {
        const s = words.slice(i, i + n).join(' ');
        if (s !== nq && skeleton(s) === sq) return s;
      }
  }
  return null;
}
