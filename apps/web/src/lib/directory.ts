/** Client for the free community directory (Cloudflare Worker). Everything here is best-effort. */
import type { Meta, ServerEntry, ServerKind } from '@janala/core';
import { stripSecrets } from '@janala/core';
import { settings } from './settings';
import { clearUsage, deviceModel, pendingUsage, usagePlatform } from './usage';

export interface DirServer {
  id: string;
  url: string;
  kind: ServerKind;
  name: string;
  roots?: string[];
  verified: boolean;
  reach: { asn: number; isp: string; ok: number; fail: number }[];
}

const base = () => settings.get().directoryUrl.replace(/\/+$/, '');
/** official builds carry a key (from the GitHub secret, never in the code); copies have none */
const APP_KEY = (import.meta.env.VITE_APP_KEY as string | undefined) ?? '';
/** the key rides in the address (a custom header would cost browsers an extra request each time) */
const withKey = (path: string) => (APP_KEY ? path + (path.includes('?') ? '&' : '?') + 'k=' + encodeURIComponent(APP_KEY) : path);
/** plain files on Cloudflare (scripts/make-catalog.mjs): free and unlimited, unlike the worker */
const CATALOG = 'https://janala-catalog.janala-bd.workers.dev';

async function call<T>(path: string, init?: RequestInit, timeout = 8000, b = base()): Promise<T | null> {
  const first = await callOnce<T>(b, path, init, timeout);
  if (!first.network || !b.startsWith('https:')) return first.data;
  // old TVs can't check some newer https certificates → try plain http
  return (await callOnce<T>('http:' + b.slice(6), path, init, timeout)).data;
}

async function callOnce<T>(b: string, path: string, init: RequestInit | undefined, timeout: number): Promise<{ network: boolean; data: T | null }> {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), timeout);
  try {
    const r = await fetch(b + withKey(path), { ...init, signal: ctrl.signal });
    if (!r.ok) return { network: false, data: null };
    return { network: false, data: (await r.json()) as T };
  } catch {
    return { network: true, data: null };
  } finally {
    clearTimeout(t);
  }
}

const post = (body: unknown): RequestInit => ({ method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

export interface Post {
  id: number;
  title: string;
  body: string;
  img: number | boolean;
  button?: string | null;
  link?: string | null;
  copy?: string | null;
  audience: string;
  starts: number;
  ends: number;
}

export const directory = {
  /** the owner's announcements (admin page → popup) */
  posts: async () => (await call<{ posts: Post[] }>('/v1/posts'))?.posts ?? [],
  postEvent: (id: number, ev: 'seen' | 'click' | 'like' | 'love' | 'meh' | 'dislike') => void call('/v1/posts/ev', post({ id, ev })),
  postImage: (id: number) => `${base()}/v1/posts/img/${id}`,
  whoami: () => call<{ asn: number; isp: string; city?: string }>('/v1/whoami'),
  /** the community server list: the free static copy first, the worker only if that fails */
  async servers(): Promise<DirServer[]> {
    const file = await call<{ rows: DirServer[] }>('/v1/servers.json', undefined, 10000, CATALOG);
    // devices the owner switched on (Insights → admin) also get the playlists still waiting for approval
    const mine = await directory.mine();
    if (file?.rows?.length) return [...file.rows, ...mine];
    return [...((await call<{ servers: DirServer[] }>('/v1/servers'))?.servers ?? []), ...mine];
  },
  /** playlists waiting for the owner's OK — only for devices the owner switched on; [] for everyone else */
  async mine(): Promise<DirServer[]> {
    const id = devId();
    if (!id) return [];
    return (await call<{ servers: DirServer[] }>('/v1/servers/mine?dev=' + id, undefined, 8000))?.servers ?? [];
  },
  /** Share a server. Secrets are stripped here AND again on the server. */
  submit(s: ServerEntry) {
    if (!settings.get().shareServers || s.kind === 'portal') return Promise.resolve(null);
    return call('/v1/servers', post({ url: stripSecrets(s.url), kind: s.kind, name: s.name, roots: s.roots }));
  },
  /** Which servers work on this internet. Only what changed since the last report is sent
   *  (plus everything once a week), not every server on every refresh. */
  reach(results: { id: string; ok: boolean; kind?: string }[]) {
    let sent: Record<string, boolean> = {};
    let at = 0;
    try {
      const j = JSON.parse(localStorage.getItem('janala:reach') || '{}');
      sent = j.sent ?? {};
      at = j.at ?? 0;
    } catch {
      /* fresh start */
    }
    const weekly = Date.now() - at > 7 * 86400_000;
    const changed = weekly ? results : results.filter((r) => sent[r.id] !== r.ok);
    if (!changed.length) return Promise.resolve(null);
    return call('/v1/reach', post({ results: changed })).then((r) => {
      if (r) {
        for (const x of changed) sent[x.id] = x.ok;
        try {
          localStorage.setItem('janala:reach', JSON.stringify({ sent, at: weekly ? Date.now() : at }));
        } catch {
          /* storage full */
        }
      }
      return r;
    });
  },
  report: (id: string, reason: string) => call('/v1/report', post({ id, reason })),
  meta: (q: string, year: number | undefined, type: string) =>
    call<Meta | null>(`/v1/meta?q=${encodeURIComponent(q)}&y=${year ?? ''}&t=${type}`, undefined, 10000),
  trending: async () => (await call<{ items: (Meta & { type: string })[] }>('/v1/trending'))?.items ?? [],
  newPair: () => call<{ code: string }>('/v1/pair', { method: 'POST' }),
  pollPair: (code: string) => call<{ url: string | null }>('/v1/pair/' + code),
  pairUrl: (code: string) => `${base()}/pair/${code}`,
};

/** this device's random id (made once, nothing personal in it); '' where storage isn't allowed */
export function devId(): string {
  try {
    let dev = localStorage.getItem('janala:dev-id');
    if (!dev) {
      dev = [...crypto.getRandomValues(new Uint8Array(12))].map((b) => b.toString(16).padStart(2, '0')).join('');
      localStorage.setItem('janala:dev-id', dev);
    }
    return dev;
  } catch {
    return '';
  }
}
/** the short code the owner types in Insights to switch this device on (first 6 of the id) */
export const deviceCode = () => devId().slice(0, 6);

/** Once a day: tells the directory "one device used Janala today" with a random id (nothing else). */
export function sayHello() {
  try {
    const day = new Date().toDateString();
    if (localStorage.getItem('janala:hello-day') === day) return;
    const dev = devId();
    if (!dev) return;
    const usage = settings.get().shareServers === false ? [] : pendingUsage();
    void call('/v1/hello', post({ dev, plat: usagePlatform(), model: deviceModel(), usage })).then((r) => {
      if (!r) return;
      localStorage.setItem('janala:hello-day', day);
      clearUsage(usage.map((u) => u.day));
    });
  } catch {
    /* private mode or no storage */
  }
}
