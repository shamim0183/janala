/** Watch later + Favourites: title keys kept on this device (localStorage), nothing online. */
import { useSyncExternalStore } from 'react';

export type ListName = 'later' | 'fav';
const KEYS: Record<ListName, string> = { later: 'janala:mylist', fav: 'janala:favs' };
const subs = new Set<() => void>();

function read(name: ListName): string[] {
  try {
    const v = JSON.parse(localStorage.getItem(KEYS[name]) || '[]');
    return Array.isArray(v) ? v.filter((x) => typeof x === 'string') : [];
  } catch {
    return [];
  }
}
const lists: Record<ListName, string[]> = { later: read('later'), fav: read('fav') };

export function toggleList(name: ListName, key: string) {
  const cur = lists[name];
  lists[name] = cur.includes(key) ? cur.filter((k) => k !== key) : [key, ...cur];
  try {
    localStorage.setItem(KEYS[name], JSON.stringify(lists[name]));
  } catch {
    /* storage full */
  }
  subs.forEach((f) => f());
}

const subscribe = (f: () => void) => {
  subs.add(f);
  return () => subs.delete(f);
};
export const useList = (name: ListName) => useSyncExternalStore(subscribe, () => lists[name]);
