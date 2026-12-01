/** IndexedDB persistence (falls back to memory on very old TVs). */
import { createStore, get, set, del } from 'idb-keyval';

let store: ReturnType<typeof createStore> | null = null;
const mem = new Map<string, unknown>();
try {
  store = createStore('bdixflix', 'kv');
} catch {
  store = null;
}

export const db = {
  async get<T>(key: string): Promise<T | undefined> {
    if (!store) return mem.get(key) as T | undefined;
    try {
      return (await get(key, store)) as T | undefined;
    } catch {
      return mem.get(key) as T | undefined;
    }
  },
  async set(key: string, value: unknown) {
    mem.set(key, value);
    if (!store) return;
    try {
      await set(key, value, store);
    } catch {
      /* quota / private mode: keep in memory */
    }
  },
  async del(key: string) {
    mem.delete(key);
    if (store) await del(key, store).catch(() => {});
  },
};
