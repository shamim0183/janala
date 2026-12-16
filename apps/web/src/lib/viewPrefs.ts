/**
 * The viewer's own layout (same as Janala Next): which Home rows show, and which Live TV categories
 * show. Saved on this device, so a kids' TV and a dad's phone can look different.
 */
import { useSyncExternalStore } from 'react';

const HOME = 'janala:home-hidden';
const LIVE = 'janala:live-hidden-cats';
const subs = new Set<() => void>();
const cache: Record<string, Set<string>> = {};

function read(key: string): Set<string> {
  if (!cache[key]) {
    try {
      cache[key] = new Set(JSON.parse(localStorage.getItem(key) || '[]') as string[]);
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
