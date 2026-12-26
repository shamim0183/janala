/** "Continue watching": which titles are in it, in which order, and the episode a series goes on with. */
import { isWatched, type Progress } from './store';

const isEpisode = (key: string) => /\|\d+x\d+$/.test(key);
/** opened for a moment only: says nothing about how far the viewer is */
const started = (p: Progress) => p.pos > 60;

/**
 * Title keys, the one played last first, with when that was. In it: something half-watched, and a series whose last watched
 * episode has another one after it (it used to disappear between two episodes).
 */
export function continueTitles(progress: Record<string, Progress>): Map<string, number> {
  const by = new Map<string, { at: number; half: boolean; last?: Progress }>();
  for (const [k, p] of Object.entries(progress)) {
    const tk = k.split('|')[0];
    let t = by.get(tk);
    if (!t) by.set(tk, (t = { at: 0, half: false }));
    t.at = Math.max(t.at, p.at);
    if (isWatched(p)) {
      if (isEpisode(k) && (!t.last || p.at > t.last.at)) t.last = p;
    } else if (started(p)) t.half = true;
  }
  return new Map(
    [...by]
      .filter(([, t]) => t.half || t.last?.more)
      .sort((a, b) => b[1].at - a[1].at)
      .map(([k, t]) => [k, t.at]),
  );
}

/** The episode to go on with: the one played last, or once that is watched the next unwatched one. undefined = nothing played
 *  yet, or nothing left. [eps] in watching order. */
export function goOnWith<E>(eps: E[], of: (e: E) => Progress | undefined): E | undefined {
  let at = 0;
  let i = -1;
  eps.forEach((e, n) => {
    const p = of(e);
    if (p && p.at > at) [at, i] = [p.at, n];
  });
  if (i < 0) return undefined;
  return isWatched(of(eps[i])) ? eps.slice(i + 1).find((e) => !isWatched(of(e))) : eps[i];
}

/** Another device keeps a series in "Continue watching" after an episode was watched: another one comes after it */
export function stillInRow(cur: Record<string, Progress>, row: { k?: string; u?: number; del?: number }[]): boolean {
  const at = new Map(row.filter((x) => x?.k && !x.del).map((x) => [String(x.k), Number(x.u || 0)]));
  const last = new Map<string, string>();
  for (const [k, v] of Object.entries(cur)) {
    const tk = k.split('|')[0];
    if (at.has(tk) && isEpisode(k) && isWatched(v) && (!last.has(tk) || v.at > cur[last.get(tk)!].at)) last.set(tk, k);
  }
  let changed = false;
  for (const [tk, k] of last) {
    if (cur[k].more || at.get(tk)! < cur[k].at) continue;
    cur[k] = { ...cur[k], more: true };
    changed = true;
  }
  return changed;
}
