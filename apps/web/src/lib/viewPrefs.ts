/**
 * The viewer's own layout (same as Janala Next): which Home rows show, and which Live TV categories
 * show. Saved on this device, so a kids' TV and a dad's phone can look different.
 */
import { currentHidden } from '../features/live_tv/domain/liveCats';
import { useSyncExternalStore } from 'react';

const HOME = 'janala:home-hidden';
const LIVE = 'janala:live-hidden-cats';
const subs = new Set<() => void>();
const cache: Record<string, Set<string>> = {};

function read(key: string): Set<string> {
  if (!cache[key]) {
    try {
      const ids = JSON.parse(localStorage.getItem(key) || '[]') as string[];
      cache[key] = new Set(key === LIVE ? currentHidden(ids) : ids);
    } catch {
      cache[key] = new Set();
    }
  }
  return cache[key];
}
function write(key: string, ids: string[], show: boolean) {
  const next = new Set(read(key));
  for (const id of ids) show ? next.delete(id) : next.add(id);
  cache[key] = next;
  try {
    localStorage.setItem(key, JSON.stringify([...next]));
  } catch {
    /* private mode */
  }
  subs.forEach((f) => f());
}
const ORDER = 'janala:home-order';
let orderCache: string[] | null = null;

/** [defaults] re-ordered by [saved]; ids not in [saved] (rows added in a later update) go right after
 *  the row they follow by default, so nothing ever disappears. Same rule as Janala Next. */
export function applyOrder(defaults: string[], saved: string[]): string[] {
  if (!saved.length) return [...defaults];
  const known = new Set(defaults);
  const out = saved.filter((id) => known.has(id));
  const placed = new Set(out);
  defaults.forEach((id, i) => {
    if (placed.has(id)) return;
    let at = 0;
    for (let j = i - 1; j >= 0; j--) {
      const k = out.indexOf(defaults[j]);
      if (k >= 0) {
        at = k + 1;
        break;
      }
    }
    out.splice(at, 0, id);
    placed.add(id);
  });
  return out;
}

/** [list] with [id] moved [delta] places; null when it can't move */
export function moveInList(list: string[], id: string, delta: number): string[] | null {
  const i = list.indexOf(id);
  const j = i + delta;
  if (i < 0 || delta === 0 || j < 0 || j >= list.length) return null;
  const next = list.filter((x) => x !== id);
  next.splice(j, 0, id);
  return next;
}

export function homeOrder(): string[] {
  if (!orderCache) {
    try {
      orderCache = JSON.parse(localStorage.getItem(ORDER) || '[]') as string[];
    } catch {
      orderCache = [];
    }
  }
  return orderCache;
}
function saveOrder(next: string[]) {
  orderCache = next;
  try {
    next.length ? localStorage.setItem(ORDER, JSON.stringify(next)) : localStorage.removeItem(ORDER);
  } catch {
    /* private mode */
  }
  subs.forEach((f) => f());
}
/** move a Home row up (-1) / down (+1) inside [current] (the rows as the viewer sees them now) */
export const moveHome = (current: string[], id: string, delta: number) => {
  const next = moveInList(current, id, delta);
  if (next) saveOrder(next);
};
export const resetHomeOrder = () => saveOrder([]);
/** the whole order at once (after a drag and drop) */
export const setHomeOrder = (ids: string[]) => saveOrder([...ids]);

/** the one-time copy from a linked device (device sync); a part left out stays as it is */
export function copyLayout(l: { home?: string[]; live?: string[]; order?: string[] }) {
  for (const [key, ids] of [[HOME, l.home], [LIVE, l.live]] as const) {
    if (!ids) continue;
    cache[key] = new Set();
    write(key, key === LIVE ? currentHidden(ids) : ids, false);
  }
  if (l.order) saveOrder(l.order);
}

const subscribe = (f: () => void) => (subs.add(f), () => void subs.delete(f));

export const homeHidden = () => read(HOME);
export const liveHidden = () => read(LIVE);
export const showsHome = (id: string) => !read(HOME).has(id);
export const setHome = (ids: string[], show: boolean) => write(HOME, ids, show);
export const setLiveCats = (cats: string[], show: boolean) => write(LIVE, cats, show);

/** React: the hidden Home row ids (re-renders on change) */
export const useHomeHidden = () => useSyncExternalStore(subscribe, homeHidden);
/** React: the hidden Live TV categories (re-renders on change) */
export const useLiveHidden = () => useSyncExternalStore(subscribe, liveHidden);
/** React: the viewer's Home row order ([] = Janala's default) */
export const useHomeOrder = () => useSyncExternalStore(subscribe, homeOrder);
