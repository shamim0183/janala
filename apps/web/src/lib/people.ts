/**
 * Search by actor / director (#148): first the cast and directors Janala already knows on this device,
 * then the person's filmography online. Only titles on the viewer's own servers come back.
 */
import { banglaToLatin, confirmPerson, norm, peopleInCatalog, respell, worksInCatalog, worksToCheck, type Title, type Work } from '@janala/core';
import { CINEMETA, getJson, type CMeta } from './meta';

export interface PeopleHit {
  name: string;
  titles: Title[];
}
export const NO_PEOPLE: PeopleHit = { name: '', titles: [] };

/** whole = every question was answered; otherwise (line down) the same name is asked again next time */
type Found = { who: { name: string; works: Work[] } | null; whole: boolean };
const asked = new Map<string, Promise<Found>>();

/** the person's best-known films and series (up to 20 each), or null when the text isn't a person's name */
async function filmography(q: string, again = true): Promise<Found> {
  let whole = true;
  const ask = async <T,>(url: string) => {
    const r = await getJson<T>(url);
    if (!r) whole = false;
    return r;
  };
  const list = async (type: 'movie' | 'series'): Promise<Work[]> => {
    const r = await ask<{ metas?: CMeta[] }>(`${CINEMETA}/catalog/${type}/top/search=${encodeURIComponent(q)}.json`);
    return (r?.metas ?? []).map((m) => ({ title: m.name, year: Number(String(m.releaseInfo ?? '').slice(0, 4)) || undefined, imdbId: m.id, type }));
  };
  const found = await Promise.all([list('movie'), list('series')]);
  const sure = await Promise.all(
    found.map(async (works) => {
      const check = await Promise.all(worksToCheck(q, works).map((w) => ask<{ meta?: CMeta }>(`${CINEMETA}/meta/${w.type}/${w.imdbId}.json`)));
      const name = confirmPerson(
        q,
        check.filter((x) => x?.meta).map((x) => [...(x!.meta!.cast ?? []), ...([] as string[]).concat(x!.meta!.director ?? [])]),
      );
      return name ? { name, works } : null;
    }),
  );
  const ok = sure.filter((x): x is { name: string; works: Work[] } => !!x);
  if (ok.length) return { who: { name: ok[0].name, works: ok.flatMap((x) => x.works) }, whole };
  const other = again ? respell(q, found[0]) : null;
  if (!other) return { who: null, whole };
  const r = await filmography(other, false);
  return { who: r.who, whole: whole && r.whole };
}

export async function findPeople(catalog: Title[], q: string, on: (h: PeopleHit) => void): Promise<void> {
  const local = peopleInCatalog(catalog, q);
  if (local.titles.length) on({ name: local.name ?? q.trim(), titles: local.titles });
  // the online list wants the usual English spelling: the known name, or the typed text in Latin letters
  const ask = local.name ?? banglaToLatin(q).trim();
  const n = norm(ask);
  // a title's own name, a year or a very short word is not a person: nothing to ask
  if (n.length < 4 || /\d/.test(n) || catalog.some((t) => norm(t.title) === n)) return;
  if (!asked.has(n)) asked.set(n, filmography(ask).catch(() => ({ who: null, whole: false })));
  const { who: web, whole } = await asked.get(n)!;
  if (!whole) asked.delete(n);
  if (!web) return;
  const seen = new Set(local.titles.map((t) => t.key));
  const titles = [...local.titles, ...worksInCatalog(catalog, web.works).filter((t) => !seen.has(t.key))];
  if (titles.length) on({ name: web.name ?? local.name ?? q.trim(), titles: titles.sort((a, b) => (b.year ?? 0) - (a.year ?? 0)) });
}
