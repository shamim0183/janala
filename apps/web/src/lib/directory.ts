/** Client for the free community directory (Cloudflare Worker). Everything here is best-effort. */
import type { Meta, ServerEntry, ServerKind } from '@janala/core';
import { mayShare, stripSecrets } from '@janala/core';
import { settings } from './settings';
import { bdDay, clearUsage, deviceModel, isTestMachine, pendingUsage, statsOn, usagePlatform } from './usage';
import { APP_VERSION } from './version';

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

export interface FootballMatch {
  id: string;
  league: string;
  code: string;
  home: string;
  away: string;
  homeLogo: string;
  awayLogo: string;
  homeScore: string;
  awayScore: string;
  state: 'in' | 'pre' | 'post';
  clock: string;
  start: string;
}

export interface Post {
  id: number;
  title: string;
  body: string;
  title_bn?: string | null;
  body_bn?: string | null;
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
  football: async () => (await call<{ matches: FootballMatch[] }>('/v1/football'))?.matches ?? [],
  cricket: async () => (await call<{ matches: FootballMatch[] }>('/v1/cricket'))?.matches ?? [],
  postEvent: (id: number, ev: 'seen' | 'click' | 'like' | 'love' | 'meh' | 'dislike') => void call('/v1/posts/ev', post({ id, ev })),
  postImage: (id: number) => `${base()}/v1/posts/img/${id}`,
  problems: (body: unknown) => call<{ ok: boolean; wait?: number }>('/v1/problem', post(body), 12000),
  whoami: () => call<{ asn: number; isp: string; city?: string; country?: string }>('/v1/whoami'),
  /** the community server list: free static snapshot first + tiny daily delta; owner's trusted devices always get fresh data */
  async servers(): Promise<DirServer[]> {
    const file = await call<{ rows: DirServer[]; at?: number; updatedAt?: number }>('/v1/servers.json', undefined, 10000, CATALOG);
    const mine = await directory.mine();
    if (file?.rows?.length) {
      const since = Number(file.updatedAt ?? file.at ?? 0);
      let delta: DirServer[] = [];
      let lastDelta = 0;
      try { lastDelta = Number(localStorage.getItem('janala:delta-at') || 0); } catch { /* ignore */ }
      if (since > 0 && Date.now() - lastDelta > 21600_000) {
        const d = await call<{ servers: DirServer[] }>('/v1/servers?since=' + since, undefined, 8000);
        if (d) {
          delta = d.servers ?? [];
          try { localStorage.setItem('janala:delta-at', String(Date.now())); } catch { /* ignore */ }
        }
      }
      const seen = new Set<string>();
      return [...mine, ...delta, ...file.rows].filter((x) => x.id && !seen.has(x.id) && (seen.add(x.id), true));
    }
    const full = (await call<{ servers: DirServer[] }>('/v1/servers'))?.servers ?? [];
    const seen = new Set<string>();
    return [...mine, ...full].filter((x) => x.id && !seen.has(x.id) && (seen.add(x.id), true));
  },
  /** fresh + review servers for owner's trusted devices; non-trusted devices only re-check once a week to save Worker requests */
  async mine(): Promise<DirServer[]> {
    const id = devId();
    if (!id) return [];
    let trusted = false;
    let checkedAt = 0;
    try {
      trusted = localStorage.getItem('janala:trusted') === '1';
      checkedAt = Number(localStorage.getItem('janala:trusted-at') || 0);
    } catch { /* ignore */ }
    if (!trusted && checkedAt > 0 && Date.now() - checkedAt < 7 * 86400_000) return [];
    const res = await call<{ trusted?: boolean; servers: DirServer[] }>('/v1/servers/mine?dev=' + id, undefined, 8000);
    if (res) {
      try {
        localStorage.setItem('janala:trusted', res.trusted ? '1' : '0');
        localStorage.setItem('janala:trusted-at', String(Date.now()));
      } catch { /* ignore */ }
    }
    return res?.servers ?? [];
  },
  /** Share a server. Secrets are stripped here AND again on the server. */
  submit(s: ServerEntry) {
    if (!settings.get().shareServers || s.kind === 'portal' || !mayShare(s)) return Promise.resolve(null);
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
    // 13-23 Dec 2026 the device link made ids with other letters, which the server refuses: such an id goes out
    // spelled in 0-9 a-f, the stored one stays (linked devices know it)
    if (!/^[a-f0-9]+$/.test(dev)) dev = [...dev.slice(0, 20)].map((c) => (c.charCodeAt(0) & 255).toString(16).padStart(2, '0')).join('');
    return dev;
  } catch {
    return '';
  }
}
/** the short code the owner types in Insights to switch this device on (first 6 of the id) */
export const deviceCode = () => devId().slice(0, 6);

let helloAt = 0;
/** Once a day: tells the directory "one device used Janala today" with a random id, on/off of the statistics, and
 *  the finished days' totals when they are on. Safe to call often: it asks at most once an hour until it worked. */
export function sayHello() {
  try {
    if (isTestMachine()) return;
    const today = bdDay();
    // noted at the very first run, also when today's hello has gone already: otherwise sending starts a day late
    let from = localStorage.getItem('janala:stats-from') ?? '';
    if (!from) localStorage.setItem('janala:stats-from', (from = today));
    if (localStorage.getItem('janala:hello-day') === today || Date.now() - helloAt < 3600_000) return;
    const dev = devId();
    if (!dev) return;
    helloAt = Date.now();
    // anonymous statistics unless switched off in Settings; the daily random count always
    const choice = settings.get().shareStats; // off: 1 / 0 only goes into the day's totals of devices with it off / on
    const stats = statsOn(choice, from, today);
    // without a choice, minutes counted before the viewer was told are never sent
    const usage = !stats ? [] : pendingUsage().filter((u) => choice || u.day > from);
    void call<{ problems?: boolean }>('/v1/hello', post({ dev, plat: usagePlatform(), model: stats ? deviceModel() : '', usage, off: choice === false ? 1 : 0 })).then((r) => {
      if (!r) return;
      localStorage.setItem('janala:hello-day', today);
      localStorage.setItem('janala:problems-ok', r.problems ? '1' : '0'); // the server takes problem reports (lib/problems.ts)
      // when off, the minutes counted on this device are dropped, not kept for later
      clearUsage((stats ? usage : pendingUsage()).map((u) => u.day));
    });
  } catch {
    /* private mode or no storage */
  }
}

/** Maps the current hash route to a safe general section name (never film/channel names or searches). */
function currentActivity(): string {
  const h = (location.hash || '').replace(/^#/, '').split('?')[0].toLowerCase();
  if (!h || h === '/') return 'home';
  if (h.startsWith('/play')) return 'play';
  if (h.startsWith('/live')) return 'live';
  if (h.startsWith('/search')) return 'search';
  if (h.startsWith('/browse/series')) return 'series';
  if (h.startsWith('/browse')) return 'movies';
  if (h.startsWith('/title')) return 'title';
  if (h.startsWith('/downloads')) return 'downloads';
  if (h.startsWith('/local')) return 'local';
  if (h.startsWith('/servers')) return 'servers';
  if (h.startsWith('/settings')) return 'settings';
  return 'other';
}

const PING_EVERY = 3 * 60_000;
const PING_MIN_GAP = 20_000;
let presenceStarted = false;
let lastPingAt = 0;
let lastPingAct = '';
let pingSentEver = false;

function sendPing(force = false) {
  try {
    if (isTestMachine() || document.visibilityState !== 'visible') return;
    const today = bdDay();
    const from = localStorage.getItem('janala:stats-from') ?? today;
    if (!statsOn(settings.get().shareStats, from, today)) return;
    const dev = devId();
    if (!dev) return;
    const act = currentActivity();
    const now = Date.now();
    if (!force && now - lastPingAt < (act === lastPingAct ? PING_EVERY : PING_MIN_GAP)) return;
    lastPingAt = now;
    lastPingAct = act;
    pingSentEver = true;
    void call('/v1/ping', post({ dev, plat: usagePlatform(), model: deviceModel(), ver: APP_VERSION, act }), 6000);
  } catch {
    /* offline or private mode */
  }
}

function sendBye() {
  try {
    if (!pingSentEver || isTestMachine()) return;
    const dev = devId();
    if (!dev) return;
    pingSentEver = false;
    const url = base() + withKey('/v1/bye');
    const body = JSON.stringify({ dev });
    if (navigator.sendBeacon) {
      navigator.sendBeacon(url, new Blob([body], { type: 'text/plain' }));
    } else {
      void fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body, keepalive: true }).catch(() => {});
    }
  } catch {
    /* ignore */
  }
}

/** Lightweight foreground heartbeat (~every 3 min) for the admin live-online counter; off when statistics are off. */
export function startOnlinePresence() {
  if (presenceStarted || isTestMachine()) return;
  presenceStarted = true;
  setTimeout(() => sendPing(true), 10_000);
  setInterval(() => sendPing(false), 60_000);
  window.addEventListener('hashchange', () => setTimeout(() => sendPing(false), 400));
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') setTimeout(() => sendPing(false), 2000);
    else sendBye();
  });
  window.addEventListener('pagehide', sendBye);
}
