/** My List (watch later / favourites): title keys kept on this device. */
import { useSyncExternalStore } from 'react';

const KEY = 'janala:mylist';
const subs = new Set<() => void>();
let keys: string[] = (() => {
  try {
    const v = JSON.parse(localStorage.getItem(KEY) || '[]');
    return Array.isArray(v) ? v.filter((x) => typeof x === 'string') : [];
  } catch {
    return [];
  }
})();

export function toggleMyList(key: string) {
  keys = keys.includes(key) ? keys.filter((k) => k !== key) : [key, ...keys];
  try {
    localStorage.setItem(KEY, JSON.stringify(keys));
  } catch {
    /* storage full */
  }
  subs.forEach((f) => f());
}

const subscribe = (f: () => void) => {
  subs.add(f);
  return () => subs.delete(f);
};
export const useMyList = () => useSyncExternalStore(subscribe, () => keys);
