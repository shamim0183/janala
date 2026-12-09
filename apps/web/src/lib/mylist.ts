/** Watch later + Favourites: title keys kept on this device (localStorage), optionally synced via QR pairing. */
import { useSyncExternalStore } from 'react';

export type ListName = 'later' | 'fav';
const KEYS: Record<ListName, string> = { later: 'janala:mylist', fav: 'janala:favs' };
const META_KEYS: Record<ListName, string> = { later: 'janala:mylist:meta', fav: 'janala:favs:meta' };
const subs = new Set<() => void>();
let changeHook: (() => void) | null = null;

export function onListChange(fn: () => void) {
  changeHook = fn;
}

function read(name: ListName): string[] {
  try {
    const v = JSON.parse(localStorage.getItem(KEYS[name]) || '[]');
    return Array.isArray(v) ? v.filter((x) => typeof x === 'string') : [];
  } catch {
    return [];
  }
}

function readMeta(name: ListName): Record<string, { u: number; del?: 1 }> {
  try {
    const v = JSON.parse(localStorage.getItem(META_KEYS[name]) || '{}');
    return v && typeof v === 'object' ? v : {};
  } catch {
    return {};
  }
}

const lists: Record<ListName, string[]> = { later: read('later'), fav: read('fav') };

export function toggleList(name: ListName, key: string) {
  const cur = lists[name];
  const removing = cur.includes(key);
  lists[name] = removing ? cur.filter((k) => k !== key) : [key, ...cur];
  const meta = readMeta(name);
  meta[key] = removing ? { u: Date.now(), del: 1 } : { u: Date.now() };
  try {
    localStorage.setItem(KEYS[name], JSON.stringify(lists[name]));
    localStorage.setItem(META_KEYS[name], JSON.stringify(meta));
  } catch {
    /* storage full */
  }
  subs.forEach((f) => f());
  changeHook?.();
}

export function exportListForSync(name: ListName): { k: string; u: number; del?: 1 }[] {
  const meta = readMeta(name);
  const out: Record<string, { k: string; u: number; del?: 1 }> = {};
  for (const [k, v] of Object.entries(meta)) {
    if (v && typeof v === 'object') out[k] = v.del ? { k, u: v.u || 0, del: 1 } : { k, u: v.u || 0 };
  }
  const cur = lists[name];
  const now = Date.now();
  for (let i = 0; i < cur.length; i++) {
    if (!out[cur[i]]) out[cur[i]] = { k: cur[i], u: now - i * 1000 };
  }
  return Object.values(out);
}

export function applyRemoteList(name: ListName, remote: unknown) {
  if (!Array.isArray(remote)) return;
  const meta = readMeta(name);
  let dirty = false;
  for (let i = 0; i < remote.length; i++) {
    const item = remote[i] as { k?: string; u?: number; del?: 1 } | null;
    if (!item || typeof item.k !== 'string' || !item.k) continue;
    const ru = Number(item.u || 0);
    const lu = meta[item.k]?.u ?? -1;
    if (ru >= lu) {
      meta[item.k] = item.del ? { u: ru, del: 1 } : { u: ru };
      dirty = true;
    }
  }
  if (!dirty) return;
  const active = Object.entries(meta)
    .filter(([, v]) => !v.del)
    .sort((a, b) => (b[1].u || 0) - (a[1].u || 0))
    .map(([k]) => k);
  lists[name] = active;
  try {
    localStorage.setItem(KEYS[name], JSON.stringify(active));
    localStorage.setItem(META_KEYS[name], JSON.stringify(meta));
  } catch {
    /* ignore */
  }
  subs.forEach((f) => f());
}

const subscribe = (f: () => void) => {
  subs.add(f);
  return () => subs.delete(f);
};
export const useList = (name: ListName) => useSyncExternalStore(subscribe, () => lists[name]);
