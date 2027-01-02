/**
 * The brain of the app:
 *   1. load saved servers + cached titles instantly (works offline)
 *   2. fetch the community list, probe which servers work on THIS ISP
 *   3. scan working servers in the background, newest first
 *   4. merge everything into one catalog and fetch posters/info for what's on screen
 */

import {
  buildCatalog,
  buildRows,
  connectorFor,
  detectServer,
  expandDiscovered,
  isLiveKind,
  probe,
  toServerEntry,
  type Channel,
  type Ctx,
  type Episode,
  type MediaFile,
  type Meta,
  type RawItem,
  type ServerEntry,
  type Title,
  serverIdFor,
  autoindexList,
  h5aiList,
  type DirEntry,
  mayShare,
  isCamItem,
  withoutCam,
  isPlaylist,
} from '@janala/core';
import { db } from './db';
import { directory } from './directory';
import { settings } from './settings';
import { knownServers, probeAll } from './discover';
import { fetchMeta } from './meta';
import { httpClient } from './http';
import { isAndroid, isOldEngine, isTV } from './platform';
import { lastSpot } from './native';
import { checkServers } from './serverCheck';
import { continueTitles } from './continueRow';
import { shareChannels, shareFromPhone } from './shelf';
import { indexProgress, useStore, toast, type Progress } from './store';
import { t } from './i18n';
import { asksMany, canBrowseServers } from './http';
import { listNow } from './mylist';
import { lookForEpisodes } from './newEpisodes';
import { loadHealth, runHealth, channelFailed as healthFailed, copyFailed, lineUp, WATCH, type Probed } from './channelHealth';
import { liveCatRank, liveInfo } from '../features/live_tv/domain/liveCats';
import { liveKey } from '../features/live_tv/domain/liveKey';
import { videoAnswers } from './channelVideo';

const ctx = (): Ctx => ({ http: httpClient() });
/** TVs stay on one ISP */
const FIXED = isTV();
/** old, slow TV engine → lighter background work (see isOldEngine) */
const LITE = isOldEngine();
/** TV library size cap per server (Settings → TV Movie Library Size): fast 800, more 2500, full unlimited */
function litePerServer(): number {
  const mode = settings.get().tvLimit;
  if (mode === 'full') return 0;
  if (mode === 'more') return 2500;
  return 800;
}
const newestFirst = (list: RawItem[]) => {
  const lim = LITE ? litePerServer() : 0;
  return lim > 0 && list.length > lim ? [...list].sort((a, b) => (b.addedAt ?? 0) - (a.addedAt ?? 0)).slice(0, lim) : list;
};

const items = new Map<string, RawItem[]>();
let metas = new Map<string, Meta | null>();
let trendingIds = new Set<string>();
let rebuildTimer: ReturnType<typeof setTimeout> | null = null;
let lastInputAt = 0;
if (LITE && typeof window !== 'undefined') {
  window.addEventListener('keydown', () => { lastInputAt = Date.now(); }, { passive: true });
}

function enabledServers() {
  return useStore.getState().servers.filter((s) => s.enabled !== false);
}

function rebuild() {
  const live = new Set(
    enabledServers()
      .filter((s) => s.reachable !== false)
      .map((s) => s.id),
  );
  const all: RawItem[] = [];
  const noCam = settings.get().hideCam;
  for (const [id, list] of items) if (live.has(id)) for (const it of list) if (!noCam || !isCamItem(it)) all.push(it);
  const known = new Map<string, Meta>();
  for (const [k, v] of metas) if (v) known.set(k, v);
  const catalog = buildCatalog(all, known);
  const p = useStore.getState().progress;
  const watched = Object.entries(p)
    .filter(([, v]) => v.pos > 120)
    .map(([k]) => k.split('|')[0]);
  const rows = buildRows(catalog, {
    trending: trendingIds,
    continueKeys: [...continueTitles(p).keys()],
    pin: settings.get().pinRows,
    watched: [...new Set(watched)],
  });
  useStore.setState({ catalog, rows });
  queueMeta(rows.flatMap((r) => r.items.slice(0, LITE ? 10 : 18)));
}

/** a setting that changes which titles show (hide CAM prints) */
export const rebuildCatalog = () => rebuild();

function scheduleRebuild(ms = 800) {
  if (rebuildTimer) return;
  const run = () => {
    rebuildTimer = null;
    if (LITE && Date.now() - lastInputAt < 5000) {
      rebuildTimer = setTimeout(run, 3000);
      return;
    }
    rebuild();
  };
  rebuildTimer = setTimeout(run, ms);
}

async function saveServers() {
  await db.set('servers', useStore.getState().servers);
}

function patchServer(id: string, patch: Partial<ServerEntry>) {
  useStore.setState((s) => ({
    servers: s.servers.map((x) => (x.id === id ? { ...x, ...patch } : x)),
  }));
}

// ── metadata (posters, overview, rating) ────────────────────────────────────
const metaQueue: Title[] = [];
let metaRunning = 0;
const pendingMeta = new Map<string, Meta>();
let metaFlushTimer: ReturnType<typeof setTimeout> | null = null;

/** Patch newly fetched posters/ratings directly onto existing rows & catalog without rebuilding 29k+ titles. */
function flushPendingMeta() {
  metaFlushTimer = null;
  if (!pendingMeta.size) return;
  if (LITE && Date.now() - lastInputAt < 1800) {
    metaFlushTimer = setTimeout(flushPendingMeta, 1500);
    return;
  }
  const batch = new Map(pendingMeta);
  pendingMeta.clear();
  useStore.setState((s) => {
    let catChanged = false;
    const catalog = s.catalog.map((it) => {
      const m = batch.get(it.key);
      if (!m) return it;
      catChanged = true;
      return { ...it, meta: m };
    });
    if (!catChanged) return s;
    const rows = s.rows.map((r) => {
      let rowChanged = false;
      const items = r.items.map((it) => {
        const m = batch.get(it.key);
        if (!m) return it;
        rowChanged = true;
        return { ...it, meta: m };
      });
      return rowChanged ? { ...r, items } : r;
    });
    return { catalog, rows };
  });
}

function queueMeta(titles: Title[]) {
  for (const t of titles) if (!metas.has(t.key) && !metaQueue.includes(t)) metaQueue.push(t);
  pumpMeta();
}
function pumpMeta() {
  const maxParallel = LITE ? 2 : 6;
  while (metaRunning < maxParallel && metaQueue.length) {
    const tt = metaQueue.shift()!;
    if (metas.has(tt.key)) continue;
    metaRunning++;
    metas.set(tt.key, null);
    fetchMeta(tt.title, tt.year, tt.type)
      .then((m) => {
        if (m) {
          metas.set(tt.key, m);
          pendingMeta.set(tt.key, m);
          if (!metaFlushTimer) metaFlushTimer = setTimeout(flushPendingMeta, LITE ? 2200 : 500);
        }
      })
      .finally(() => {
        metaRunning--;
        if (!metaQueue.length) {
          if (pendingMeta.size && !metaFlushTimer) metaFlushTimer = setTimeout(flushPendingMeta, 300);
          db.set(
            'metas',
            [...metas].filter(([, v]) => v),
          );
        }
        pumpMeta();
      });
  }
}
export function ensureMeta(tt: Title) {
  if (!metas.has(tt.key)) queueMeta([tt]);
}

// ── servers ─────────────────────────────────────────────────────────────────
async function scanServer(s: ServerEntry) {
  const conn = connectorFor(s.kind);
  if (!conn) return;
  if (isLiveKind(s.kind)) {
    try {
      const ch = await conn.channels!(ctx(), s);
      const others = useStore.getState().channels.filter((c) => c.serverId !== s.id);
      useStore.setState({ channels: [...others, ...ch] });
      await db.set('channels:' + s.id, ch);
      scheduleHealth();
      patchServer(s.id, { lastScan: Date.now() });
      await saveServers();
    } catch {
      /* offline */
    }
    return;
  }
  // found automatically and never scanned: make sure it's a media server before a full crawl
  if (s.source === 'discovered' && !s.lastScan && !items.get(s.id)?.length && !(await hasContent(s))) {
    removeServer(s.id);
    return;
  }
  // TVs: the app's own background rounds run quietly (no turning SCAN ring in the menu);
  // a Scan the viewer pressed shows its progress
  const quiet = FIXED && !userAsked;
  useStore.setState({ scan: { active: true, server: s.name, items: 0, quiet } });
  // a big server takes minutes; if the app is closed half-way, it isn't started again on the next
  // open (only after 6 hours), and what was found so far is kept
  patchServer(s.id, { lastTry: Date.now() });
  await saveServers();
  const fresh: RawItem[] = [];
  const old = items.get(s.id) ?? [];
  try {
    // an old TV has a weak CPU: crawl gently and refresh the screen rarely, so the remote stays responsive
    // weak TVs: a big server could keep the chip spinning (and the remote sluggish) for an hour —
    // stop after 4 minutes with what was found; the rest comes on the next scan
    const stop = new AbortController();
    const cap = LITE ? window.setTimeout(() => stop.abort(), (userAsked && litePerServer() === 0 ? 15 : 4) * 60_000) : 0;
    try {
    for await (const it of conn.scan(ctx(), s, {
      concurrency: LITE ? 2 : 4,
      maxItems: LITE && litePerServer() > 0 ? litePerServer() : undefined,
      signal: stop.signal,
    })) {
      fresh.push(it);
      if (fresh.length % (LITE ? 1000 : 100) === 0) {
        // show new things as they arrive, keep older cached ones meanwhile
        const seen = new Set(fresh.map((f) => f.ref));
        items.set(s.id, [...fresh, ...old.filter((o) => !seen.has(o.ref))]);
        useStore.setState({
          scan: { active: true, server: s.name, items: fresh.length, quiet },
        });
        scheduleRebuild(LITE ? 15000 : 1200);
        if (fresh.length % 1000 === 0) void db.set('items:' + s.id, items.get(s.id));
      }
    }
    } catch (e) {
      if (!stop.signal.aborted) throw e; // out of time: keep what was found
    } finally {
      clearTimeout(cap);
    }
    const cut = stop.signal.aborted; // ran out of time: a partial look, not the whole server
    if (!fresh.length && s.source === 'discovered' && !cut) {
      // found automatically but holds nothing playable → drop it quietly
      removeServer(s.id);
      return;
    }
    // cut short: keep the titles saved before that this look didn't reach
    const seen = new Set(fresh.map((f) => f.ref));
    const kept = newestFirst(cut ? [...fresh, ...old.filter((o) => !seen.has(o.ref))] : fresh);
    items.set(s.id, kept);
    patchServer(s.id, cut ? { secret: s.secret } : { lastScan: Date.now(), secret: s.secret });
    await db.set('items:' + s.id, kept);
    await saveServers();
  } catch (e) {
    console.warn('scan failed', s.name, e);
  } finally {
    useStore.setState({ scan: { active: false, items: 0 } });
    scheduleRebuild(100);
  }
}

let refreshing = false;
let refreshAgain = false;
let againForced = false;
/** the viewer pressed Scan (vs. the app's own background round) */
let userAsked = false;
/** Probe everything, update the community stats, scan stale servers. */
/** `checkServers: false` (a TV's daily job): skip asking for the server list and re-checking every
 *  server — only look inside the saved working servers for new titles. */
/**
 * @param checkServers true = check every server; 'new' = only servers never checked on this ISP
 *   (e.g. one somebody just added); false = no checking, only look for new titles
 */
export async function refresh(force = false, checkServers: boolean | 'new' = true) {
  if (refreshing) {
    refreshAgain = true;
    againForced ||= force; // Scan pressed during a background round: run it as asked afterwards
    return;
  }
  refreshing = true;
  userAsked = force;
  try {
    if (checkServers) {
      // 1) merge community servers (they arrive without secrets). The list lives on this device;
      //    new servers are fetched at most twice a day — checking them always uses the saved copy,
      //    so on any ISP the app works from what it already has.
      //    The list is a free static file (no database read); asked for once a day, it brings only
      //    what's new. A fresh install that can't reach Cloudflare uses the list built into the app.
      const lastList = Number(localStorage.getItem('janala:servers-at') || 0);
      let dir = force || Date.now() - lastList > 24 * 3600_000 ? await directory.servers() : [];
      if (dir.length) localStorage.setItem('janala:servers-at', String(Date.now()));
      else if (!useStore.getState().servers.length)
        dir = ((await import('./bundled-servers.json')) as unknown as { default: { rows: typeof dir } }).default.rows ?? [];
      const mine = useStore.getState().servers;
      const ids = new Set(mine.map((s) => s.id));
      const added = dir
        .filter((d) => !ids.has(d.id))
        .map<ServerEntry>((d) => ({
          id: d.id,
          url: d.url,
          kind: d.kind,
          name: d.name,
          roots: d.roots,
          source: 'directory',
          enabled: true,
        }));
      if (added.length) useStore.setState({ servers: [...mine, ...added] });

      // 2) which ones work on this ISP? (batched so weak TVs never choke or re-render per server)
      const list = checkServers === 'new' ? enabledServers().filter((s) => s.reachable === undefined) : enabledServers();
      const results: { id: string; ok: boolean; kind?: string }[] = [];
      const probeMap = new Map<string, { reachable: boolean; latencyMs: number }>();
      const total = list.length;
      let done = 0;
      if (total) useStore.setState({ probing: { active: true, done: 0, total } });
      let pi = 0;
      const workers = Math.min(total, LITE ? 4 : 12);
      try {
        await Promise.all(
          Array.from({ length: workers }, async () => {
            while (pi < list.length) {
              const s = list[pi++];
              const target = s.roots?.[0] ? new URL(encodeURI(s.roots[0]), s.url).toString() : s.url;
              const r = await probe(ctx(), target, 3500);
              probeMap.set(s.id, { reachable: r.ok, latencyMs: r.ms });
              results.push({ id: s.id, ok: r.ok, kind: s.kind });
              done++;
              if (done === total || done % (LITE ? 4 : 3) === 0) {
                useStore.setState({ probing: { active: true, done, total } });
              }
            }
          }),
        );
        if (probeMap.size) {
          useStore.setState((st) => ({
            servers: st.servers.map((x) => {
              const p = probeMap.get(x.id);
              return p ? { ...x, ...p } : x;
            }),
          }));
        }
      } finally {
        useStore.setState({ probing: { active: false, done, total } });
      }
      const shareable = new Set(useStore.getState().servers.filter(mayShare).map((s) => s.id));
      const report = results.filter((r) => shareable.has(r.id));
      if (report.length) directory.reach(report);
      await saveServers();
      rememberIsp();
      rebuild();
    }

    // 3) scan (fastest first, three at a time)
    // Never auto-rescan servers that were already scanned: only scan brand-new never-scanned servers
    // automatically, or when the user explicitly clicks Refresh / Rescan (force === true).
    const cachedChannels = useStore.getState().channels;
    const todo = useStore
      .getState()
      .servers.filter(
        (s) =>
          s.enabled !== false &&
          s.reachable &&
          (force ||
            (isLiveKind(s.kind) && (!s.lastScan || !cachedChannels.some((c) => c.serverId === s.id))) ||
            (!s.lastScan && !s.lastTry)),
      )
      .sort((a, b) => (isLiveKind(b.kind) ? 1 : 0) - (isLiveKind(a.kind) ? 1 : 0) || (a.latencyMs ?? 9e9) - (b.latencyMs ?? 9e9));
    let i = 0;
    // weak TVs: at most ~12 minutes of background crawling per round (a first install can have
    // 20+ servers × 4 min); servers not reached yet are picked up first on the next open
    const until = LITE && !force ? Date.now() + 12 * 60_000 : Infinity;
    await Promise.all(
      (LITE ? [0] : [0, 1, 2]).map(async () => {
        while (i < todo.length && Date.now() < until) await scanServer(todo[i++]);
      }),
    );
    if (todo.length) {
      const st = useStore.getState();
      useStore.setState({ scanDone: { at: Date.now(), servers: st.servers.filter((x) => x.enabled !== false && x.reachable).length, titles: st.catalog.length } });
    }
    // phones feed the online Stremio addon too (PCs do it from the hub)
    shareFromPhone((id) => items.get(id) ?? []);
    shareChannels();
    try {
      if (checkServers === true) localStorage.setItem('janala:refreshed-at', String(Date.now()));
      localStorage.setItem('janala:scanned-at', String(Date.now()));
    } catch {
      /* storage full */
    }
  } finally {
    refreshing = false;
    if (refreshAgain) {
      const f = againForced;
      refreshAgain = againForced = false;
      refresh(f);
    }
  }
}

let initialised = false;
/** Public TV for everyone, whatever the ISP: iptv-org's playlists on GitHub (public, updated by
 *  their bots; live servers are re-read on every refresh, so channel changes arrive by themselves).
 *  Added once; a user who removes one doesn't get it back. */
const PUBLIC_TV = [
  {
    url: 'https://iptv-org.github.io/iptv/countries/bd.m3u',
    name: 'Public TV · Bangladesh',
  },
  {
    url: 'https://iptv-org.github.io/iptv/languages/ben.m3u',
    name: 'Public TV · Bengali',
  },
];
function withPublicTv(servers: ServerEntry[]): ServerEntry[] {
  let seen: string[] = [];
  try {
    seen = JSON.parse(localStorage.getItem('janala:public-tv') || '[]');
  } catch {
    /* first run */
  }
  const add = PUBLIC_TV.filter((p) => !seen.includes(p.url)).map<ServerEntry>((p) => ({
    id: serverIdFor(p.url),
    url: p.url,
    kind: 'm3u',
    name: p.name,
    source: 'directory',
    enabled: true,
  }));
  if (!add.length) return servers;
  try {
    localStorage.setItem('janala:public-tv', JSON.stringify(PUBLIC_TV.map((p) => p.url)));
  } catch {
    /* storage full */
  }
  const ids = new Set(servers.map((s) => s.id));
  return [...servers, ...add.filter((a) => !ids.has(a.id))];
}

export async function init() {
  if (initialised) return; // must only ever run once per app start
  initialised = true;
  const servers = withPublicTv((await db.get<ServerEntry[]>('servers')) ?? []);
  useStore.setState({ servers });
  const [m, prog] = await Promise.all([db.get<[string, Meta][]>('metas'), db.get<Record<string, Progress>>('progress')]);
  metas = new Map(m ?? []);
  const progMap = prog ?? {};
  const spot = await lastSpot();
  if (spot?.key.includes('|') && (progMap[spot.key]?.at ?? 0) < spot.at) {
    progMap[spot.key] = { pos: spot.pos, dur: spot.dur, at: spot.at, label: spot.title, more: spot.more };
    void db.set('progress', progMap);
  }
  useStore.setState({ progress: progMap, progressByTitle: indexProgress(progMap) });
  const channels: Channel[] = [];
  await Promise.all(
    servers.map(async (s) => {
      if (isLiveKind(s.kind)) channels.push(...((await db.get<Channel[]>('channels:' + s.id)) ?? []));
      else items.set(s.id, newestFirst((await db.get<RawItem[]>('items:' + s.id)) ?? []));
    }),
  );
  useStore.setState({ channels, ready: true });
  if (currentAsn) void loadHealth(currentAsn).then(() => channels.length && scheduleHealth());
  // the PC app reads this to know whether it may share to the online Stremio addon
  let lastShare: boolean | undefined;
  const syncPrefs = () => {
    const share = settings.get().shareServers;
    if (share !== lastShare) db.set('prefs', { shareServers: (lastShare = share) });
  };
  syncPrefs();
  settings.subscribe(syncPrefs);
  let pins = JSON.stringify(settings.get().pinRows ?? []);
  settings.subscribe(() => {
    const now = JSON.stringify(settings.get().pinRows ?? []);
    if (now !== pins) ((pins = now), scheduleRebuild(50));
  });
  // clean up websites that an older version added as "servers"
  for (const s of servers) if (s.source === 'discovered' && s.lastScan && !isLiveKind(s.kind) && !items.get(s.id)?.length) removeServer(s.id);
  rebuild();
  daily('trending', 12, () => directory.trending()).then((list) => {
    trendingIds = new Set(list.map((x) => `tmdb:${x.tmdbId}`));
    scheduleRebuild(500);
  });
  startupRefresh()
    .then(() => {
      if (!useStore.getState().ispChangePrompt) discover();
    })
    .finally(() => {
      if (!useStore.getState().rows.length) rebuild(); // titles found a moment ago may still wait for their timer
      useStore.setState({ starting: false });
      watchEpisodes();
    });
}

/** "New episodes" on Home: a first look once the start has calmed down, then whenever a favourite series is due */
function watchEpisodes() {
  if (!canBrowseServers()) return;
  const round = () =>
    void lookForEpisodes({
      favourites: () => listNow('fav'),
      title: (k) => useStore.getState().catalog.find((x) => x.key === k),
      resolve: (t) => resolveTitle(t),
      busy: () => document.hidden || refreshing || useStore.getState().scan.active || /^#\/(play|live)/.test(location.hash),
    });
  setTimeout(round, isTV() ? 45_000 : 15_000);
  setInterval(round, 10 * 60_000);
}

/**
 * Every ISP this device has been on, and which servers answer there (server id → ms, -1 = no).
 * Home, office, a friend's house: each is checked once, then remembered — coming back to a
 * network the app already knows needs no server check at all, and no request to Cloudflare.
 */
type IspProfile = { isp?: string; at: number; reach: Record<string, number> };
const PROFILES = 'janala:isp-profiles';
function profiles(): Record<string, IspProfile> {
  try {
    return JSON.parse(localStorage.getItem(PROFILES) || '{}');
  } catch {
    return {};
  }
}
/** the network the app is on now (its ASN), once known */
let currentAsn = Number(localStorage.getItem('janala:asn') || 0) || 0;
function rememberIsp() {
  if (!currentAsn) return;
  const reach: Record<string, number> = {};
  for (const s of useStore.getState().servers) if (s.reachable !== undefined) reach[s.id] = s.reachable ? Math.round(s.latencyMs ?? 999) : -1;
  const all = profiles();
  all[currentAsn] = { isp: useStore.getState().isp, at: Date.now(), reach };
  // keep the 20 most recent networks
  const keep = Object.entries(all)
    .sort((a, b) => b[1].at - a[1].at)
    .slice(0, 20);
  try {
    localStorage.setItem(PROFILES, JSON.stringify(Object.fromEntries(keep)));
  } catch {
    /* storage full */
  }
}
/** switch every server to what is known about it on this network (unknown → checked later) */
function applyProfile(p: IspProfile) {
  useStore.setState((st) => ({
    isp: p.isp ?? st.isp,
    servers: st.servers.map((x) => {
      const r = p.reach[x.id];
      return r === undefined ? { ...x, reachable: undefined, latencyMs: undefined } : { ...x, reachable: r >= 0, latencyMs: r >= 0 ? r : undefined };
    }),
  }));
}
const urlOf = (s: ServerEntry) => (s.roots?.[0] ? new URL(encodeURI(s.roots[0]), s.url).toString() : s.url);
/** do the two fastest working servers still answer? (no Cloudflare request) */
async function sameNetwork(): Promise<boolean> {
  const known = useStore.getState().servers.filter((s) => s.enabled !== false && s.reachable && !isLiveKind(s.kind));
  if (!known.length) return false;
  const fastest = [...known].sort((a, b) => (a.latencyMs ?? 9e9) - (b.latencyMs ?? 9e9)).slice(0, 2);
  const ok = await Promise.all(fastest.map((s) => probe(ctx(), urlOf(s), 4000).then((r) => r.ok)));
  return ok.some(Boolean);
}

/**
 * Start: try the two fastest saved servers. They answer → same network as last time: no server
 * check (only servers added since then are tried). They don't → the network changed: ask once
 * which ISP this is. Known ISP → its saved list, no check. New ISP → check everything once and
 * remember it.
 */
async function startupRefresh() {
  const last = Number(localStorage.getItem('janala:refreshed-at') || 0);
  if (last && (await sameNetwork())) {
    const known = currentAsn ? profiles()[currentAsn] : undefined;
    if (known?.isp) useStore.setState({ isp: known.isp });
    // devices from before ISPs were remembered: learn this network's name once
    if (!currentAsn)
      directory.whoami().then(
        (w) => (noteAsn(w), rememberIsp()),
        () => {},
      );
    // websites on the open internet answer on every network and can fool the quick test above:
    // confirm which ISP this is in the background (one tiny request, no database) and switch if it changed
    else
      directory.whoami().then(
        (w) => {
          noteCountry(w?.country);
          if (w?.asn && currentAsn && w.asn !== currentAsn) void onNetwork(w, currentAsn);
        },
        () => {},
      );
    // Never force a full server re-check automatically; only probe brand-new servers
    return refresh(false, 'new');
  }
  // the network changed: until we know which one this is, nothing is saved under the old ISP
  const prevAsn = currentAsn;
  currentAsn = 0;
  try {
    localStorage.removeItem('janala:asn');
  } catch {
    /* no storage */
  }
  const w = await directory.whoami().catch(() => null);
  return onNetwork(w, prevAsn);
}

/** User confirmed refresh on the "New ISP detected" popup */
export async function confirmIspRefresh() {
  useStore.setState({ ispChangePrompt: undefined });
  await refresh(true);
  discover(localStorage.getItem('janala:dev') !== '1');
}

export function dismissIspPrompt() {
  useStore.setState({ ispChangePrompt: undefined });
}

const OUTSIDE_BD_KEY = 'janala:outside-bd-seen';
function noteCountry(country?: string) {
  const cc = String(country || '').trim().toUpperCase();
  if (!/^[A-Z]{2}$/.test(cc) || cc === 'BD') return;
  try {
    if (localStorage.getItem(OUTSIDE_BD_KEY) === '1') return;
  } catch {
    /* no storage */
  }
  useStore.setState({ outsideBdCountry: cc });
}
export function dismissOutsideBd() {
  useStore.setState({ outsideBdCountry: undefined });
  try {
    localStorage.setItem(OUTSIDE_BD_KEY, '1');
  } catch {
    /* no storage */
  }
}

/** the app is on network `w` (null = Cloudflare didn't say): use what's known about it, else prompt or check once on first install */
async function onNetwork(w: { asn: number; isp: string; country?: string } | null, prevAsn: number) {
  if (w?.asn && w.asn !== prevAsn) {
    try {
      localStorage.removeItem('janala:asn');
    } catch {
      /* no storage */
    }
  }
  noteAsn(w);
  // Cloudflare didn't answer: assume the network we were on before (it usually is)
  if (!w && prevAsn) noteAsn({ asn: prevAsn, isp: profiles()[prevAsn]?.isp ?? '' });
  const asn = w?.asn || prevAsn;
  const p = asn ? profiles()[asn] : undefined;
  if (p) {
    if (w?.asn && w.asn !== prevAsn) toast(t('networkChanged').replace('{isp}', w.isp || ''));
    applyProfile(p);
    await saveServers();
    rebuild();
    // Saved ISP profile exists: trust it (full re-check only when the user clicks Refresh/Rescan)
    return refresh(false, 'new');
  }
  const hasHistory =
    prevAsn !== 0 ||
    Object.keys(profiles()).length > 0 ||
    useStore.getState().servers.some((s) => s.reachable || s.lastScan);
  if (hasHistory) {
    // Existing user moved to a new ISP where old servers don't answer: ask before scanning
    useStore.setState({ ispChangePrompt: { isp: w?.isp || '', asn } });
    return;
  }
  // Brand-new install: check every server once automatically and remember this ISP
  await refresh();
  discover(localStorage.getItem('janala:dev') !== '1');
}
function noteAsn(w: { asn: number; isp: string; country?: string } | null | undefined) {
  noteCountry(w?.country);
  if (!w?.asn) return;
  currentAsn = w.asn;
  useStore.setState({ isp: w.isp });
  void loadHealth(w.asn).then(scheduleHealth);
  try {
    localStorage.setItem('janala:asn', String(w.asn));
  } catch {
    /* storage full */
  }
}

/** User typed / scanned / paired a link. Returns how many servers were added. */
export async function addServer(input: string): Promise<{ added: ServerEntry[] }> {
  const d = await detectServer(ctx(), input);
  const candidates = d.kind === 'portal' ? await expandDiscovered(ctx(), d.discovered) : [d];
  if (d.kind !== 'portal' && d.discovered.length) {
    // partner servers listed on the page ("Partner FTP", portals)
    expandDiscovered(ctx(), d.discovered).then((more) => more.forEach((x) => upsert(toServerEntry(x, 'discovered'))));
  }
  // #5: detection itself already opened every candidate from this network, so it isn't probed again (a second
  // short probe of the site's front page failed on slow servers and on ones whose front page is 403/404, and said
  // "doesn't open from your ISP" for a server that works). A site that opens but lists no server Janala can read
  // now says so, instead of "unreachable".
  if (!candidates.length) throw new Error(t('notSupported'));
  const added = candidates.map((x) => upsert(toServerEntry(x, 'user')));
  return { added };
}

/** The viewer's yes for one playlist they added: now its address may be shared (never a personal link). */
export async function sharePlaylist(id: string) {
  patchServer(id, { shared: true });
  await saveServers();
  const s = useStore.getState().servers.find((x) => x.id === id);
  if (s) await directory.submit(s);
}

function upsert(s: ServerEntry, opts: { scan?: boolean } = {}): ServerEntry {
  const list = useStore.getState().servers;
  const prev = list.find((x) => x.id === s.id);
  const merged: ServerEntry = prev
    ? {
        ...prev,
        ...s,
        name: prev.source === 'user' ? prev.name : s.name,
        roots: [...new Set([...(prev.roots ?? []), ...(s.roots ?? [])])],
        secret: s.secret ?? prev.secret,
        enabled: prev.enabled === false && s.source === 'discovered' ? false : true,
        reachable: true,
      }
    : { ...s, reachable: true };
  useStore.setState({
    servers: prev ? list.map((x) => (x.id === s.id ? merged : x)) : [merged, ...list],
  });
  saveServers();
  directory.submit(merged);
  if (opts.scan !== false) scanServer(merged);
  if (merged.latencyMs === undefined) {
    const target = merged.roots?.[0] ? new URL(encodeURI(merged.roots[0]), merged.url).toString() : merged.url;
    probe(ctx(), target, 5000).then((r) => patchServer(merged.id, { latencyMs: r.ms }));
  }
  return merged;
}

/** Does this server actually have movies / channels? (ISP homepages on public lists don't.) */
async function hasContent(e: ServerEntry, ms = 25000): Promise<boolean> {
  const conn = connectorFor(e.kind);
  if (!conn) return false;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), ms);
  try {
    if (isLiveKind(e.kind)) return ((await conn.channels?.(ctx(), e)) ?? []).length > 0;
    for await (const it of conn.scan(ctx(), e, {
      concurrency: 4,
      maxItems: 3,
      signal: ctrl.signal,
    })) {
      if (it.title) return true;
    }
    return false;
  } catch {
    return false;
  } finally {
    clearTimeout(timer);
  }
}

// ── auto-discovery from the built-in list ───────────────────────────────────
const DISCOVER_EVERY = 3 * 24 * 3600_000;
let discovering = false;
/** Try every known BDIX server; add the ones that answer on this connection. */
export async function discover(force = false, fromStart = false) {
  if (discovering) return;
  // QA / dev runs against mock servers: don't probe the real internet unless asked
  if (!force && localStorage.getItem('janala:dev') === '1') return;
  const last = (await db.get<number>('discoveredAt')) ?? 0;
  // an app update that brings new known servers checks again right away, not after 3 days
  const knownCount = (await knownServers()).length;
  const checkedCount = (await db.get<number>('discoveredCount')) ?? 0;
  if (!force && Date.now() - last < DISCOVER_EVERY && knownCount <= checkedCount) return;
  // TVs: one complete search is enough (they stay on one ISP); a cut-short one still finishes
  if (!force && isTV() && last && !(await db.get('discoverCursor'))) return;
  discovering = true;
  try {
    const known = await knownServers();
    const have = new Set(useStore.getState().servers.map((s) => s.id));
    const byUrl = new Map(known.map((k) => [k.u, k]));
    const total = known.length;
    let done = 0;
    let found = 0;
    // a round that was cut short (app closed) carries on where it stopped instead of starting over
    const saved = (await db.get<{ at: number; done: number; total: number }>('discoverCursor')) ?? null;
    const resume = !fromStart && saved && saved.total === total && Date.now() - saved.at < DISCOVER_EVERY ? saved : null;
    const roundAt = resume?.at ?? Date.now();
    done = resume?.done ?? 0;
    if (!resume && last && !force) toast(t('serversUpdating'));
    useStore.setState({ discovery: { active: true, done, total, found } });
    const from = done;
    let saveAt = from + 100;
    const urls = known.slice(from).map((k) => k.u);
    await checkServers({
      urls,
      ask: (list, onEach) => probeAll(ctx(), list, onEach),
      inspectors: LITE ? 3 : 8,
      inspectMs: 45_000,
      inspect: async (url, ms) => {
        const d = await detectServer(ctx(), url);
        if (d.kind === 'portal') return; // portals are just link pages
        const entry = toServerEntry(d, 'discovered');
        if (have.has(entry.id)) return;
        const k = byUrl.get(url);
        if (k?.n && (!entry.name || /^(index|h5ai|home|welcome|directory|ftp)/i.test(entry.name) || entry.name === new URL(entry.url).host)) entry.name = k.n;
        entry.latencyMs = ms;
        if (!(await hasContent(entry))) return; // a website, not a media server
        if (have.has(entry.id)) return; // the same server under another address, a moment earlier
        upsert(entry, { scan: false });
        have.add(entry.id);
        found++;
        useStore.setState({ discovery: { active: true, done, total, found } });
      },
      onDone: (n, upTo) => {
        done = from + n;
        if (done % (LITE ? 100 : 20) === 0 || done === total) useStore.setState({ discovery: { active: true, done, total, found } });
        if (from + upTo >= saveAt) {
          saveAt = from + upTo + 100;
          void db.set('discoverCursor', { at: roundAt, done: from + upTo, total });
        }
      },
    });
    await db.del('discoverCursor');
    await db.set('discoveredAt', Date.now());
    await db.set('discoveredCount', total);
    useStore.setState({ discovery: { active: false, done, total, found } });
    if (found) {
      toast(`${found} ${t('newServersFound')}`);
      refresh(false, 'new');
    }
  } finally {
    discovering = false;
    useStore.setState((s) => ({
      discovery: s.discovery && { ...s.discovery, active: false },
    }));
  }
}

export async function removeServer(id: string) {
  useStore.setState((s) => ({
    servers: s.servers.map((x) => (x.id === id ? { ...x, enabled: false } : x)),
    channels: s.channels.filter((c) => c.serverId !== id),
  }));
  items.delete(id);
  await db.del('items:' + id);
  await saveServers();
  rebuild();
}

export async function rescan(id: string) {
  const s = useStore.getState().servers.find((x) => x.id === id);
  if (s) {
    patchServer(id, { enabled: true });
    await scanServer({ ...s, enabled: true });
    toast(`${s.name}: ${items.get(id)?.length ?? 0} ${t('items')}`);
  }
}

// ── playback helpers ────────────────────────────────────────────────────────
export interface SourceOption {
  server: ServerEntry;
  item: RawItem;
  files: MediaFile[];
  episodes?: Episode[];
  overview?: string;
  partial?: boolean;
}

/** Resolve every server that has this title, fastest first. */
export async function resolveTitle(title: Title, onEach?: (o: SourceOption) => void): Promise<SourceOption[]> {
  const servers = new Map(useStore.getState().servers.map((s) => [s.id, s]));
  const srcs = title.sources
    .map((it) => ({ it, s: servers.get(it.serverId) }))
    .filter((x): x is { it: RawItem; s: ServerEntry } => !!x.s && x.s.reachable !== false)
    .sort((a, b) => (a.s.latencyMs ?? 9e9) - (b.s.latencyMs ?? 9e9));
  const out: SourceOption[] = [];
  await Promise.all(
    srcs.map(async ({ it, s }) => {
      try {
        const r = await connectorFor(s.kind)!.resolve(ctx(), s, it);
        const noCam = settings.get().hideCam;
        const files = noCam ? withoutCam(r.files) : r.files;
        const episodes = noCam ? r.episodes?.map((e) => ({ ...e, files: withoutCam(e.files) })).filter((e) => e.files.length) : r.episodes;
        if (!files.length && !episodes?.length) return;
        const o: SourceOption = {
          server: s,
          item: it,
          files,
          episodes,
          overview: r.overview,
          partial: r.partial,
        };
        out.push(o);
        onEach?.(o);
      } catch {
        /* server down */
      }
    }),
  );
  return out.sort((a, b) => (a.server.latencyMs ?? 9e9) - (b.server.latencyMs ?? 9e9));
}

// ── which live channels play on this internet (see channelHealth.ts) ──────────
let healthT: ReturnType<typeof setTimeout> | null = null;
function scheduleHealth() {
  if (healthT) clearTimeout(healthT);
  // a calm start first (TV boxes are slow while everything loads)
  healthT = setTimeout(() => {
    healthT = null;
    if (!currentAsn) return;
    const weak = isTV() || isOldEngine();
    if (weak) WATCH.everyMs = 2500; // TV: a channel plays the whole time Live TV is open
    void (async () => {
      const list = useStore.getState().channels;
      // phones read only the start of each answer from 0.44, so more fit on the line at once; a TV's engine chokes on many
      const many = isAndroid() && !weak && (await asksMany());
      await runHealth([...list], probeChannel, weak ? { hosts: 6, channels: 3 } : many ? { hosts: 40, channels: 24 } : { hosts: 8, channels: 8 }, healthOrder());
      // lists that arrived meanwhile have to be checked too, not only at the next start
      if (useStore.getState().channels !== list) scheduleHealth();
    })();
  }, isTV() ? 25000 : 4000);
}

/** what is checked first: the favourites, then the categories as Live TV shows them (Bangladesh, Bangla News, …) */
function healthOrder(): (c: Channel) => number {
  let favs = new Set<string>();
  try {
    const l = JSON.parse(localStorage.getItem('janala:live-favs') || '[]');
    if (Array.isArray(l)) favs = new Set(l);
  } catch {
    /* no storage */
  }
  const known = new Map<Channel, number>();
  return (c) => {
    let o = known.get(c);
    if (o === undefined) known.set(c, (o = favs.has(liveKey(c)) ? 0 : 1 + Math.min(...liveInfo(c).cats.map(liveCatRank))));
    return o;
  };
}

/** can this copy be played here, and how many ms does it take to answer? .m3u8 → its playlist must list video; other streams → a HEAD.
 *  [video]: its newest piece of video must be there too */
export async function probeChannel(c: Channel, video = false): Promise<Probed> {
  try {
    const url = await freshChannelUrl(c, 60_000);
    const hls = /\.m3u8?(\?|$)/i.test(url) || /m3u8|playlist|\/hls\//i.test(url);
    const t0 = Date.now();
    const r = await ctx().http({ url, method: hls ? 'GET' : 'HEAD', timeoutMs: 4000, headers: { 'User-Agent': 'VLC/3.0.18' }, maxBytes: 524288 });
    // a HEAD that the server doesn't allow still proves the host and path answer
    if (!hls && (r.status === 405 || r.status === 501)) return Date.now() - t0;
    if (r.status < 200 || r.status >= 400) return 'no';
    // a web page instead of a channel: a login page, or the ISP's "pay your bill" page while the line is cut off
    if (/^\s*<(!|html)/i.test(r.text || '')) return 'silent';
    const ms = Date.now() - t0;
    if (/\.m3u8?(\?|$)/i.test(url) && !isPlaylist(r.text || '')) return 'no';
    return video && hls && !(await videoAnswers(ctx().http, r.url || url, r.text || '')) ? 'no' : ms;
  } catch {
    return 'silent';
  }
}

/** the player couldn't play this channel (all copies with this name) */
export function reportChannelFailed(copies: Channel[]): Promise<boolean> {
  return healthFailed(copies, probeChannel, useStore.getState().channels);
}

/** the player got no picture from this copy ([slow]: one that stops again and again) */
export const reportCopyFailed = (c: Channel, slow: boolean) => copyFailed(c, slow, probeChannel, useStore.getState().channels);

/** the line works right now (some servers known to answer do): only then a silent channel is really off */
export const lineWorks = async () => (await lineUp(probeChannel, useStore.getState().channels)) === true;

export async function freshChannelUrl(c: Channel, maxAgeMs = 0): Promise<string> {
  const s = useStore.getState().servers.find((x) => x.id === c.serverId);
  const conn = s && connectorFor(s.kind);
  if (!s || !conn?.freshChannelUrl) return c.url;
  try {
    return await conn.freshChannelUrl(ctx(), s, c, maxAgeMs);
  } catch {
    return c.url;
  }
}

let progressTimer: ReturnType<typeof setTimeout> | null = null;
let syncFlushHook: (() => void) | null = null;
export function registerProgressSyncHook(fn: () => void) {
  syncFlushHook = fn;
}
export function triggerRebuildFromSync() {
  scheduleRebuild(100);
}
const CONT_DEL_KEY = 'janala:cont-del';
function readContDel(): Record<string, number> {
  try {
    const raw = JSON.parse(localStorage.getItem(CONT_DEL_KEY) || '{}');
    return raw && typeof raw === 'object' ? raw : {};
  } catch {
    return {};
  }
}
function writeContDel(m: Record<string, number>) {
  try {
    localStorage.setItem(CONT_DEL_KEY, JSON.stringify(m));
  } catch {
    /* private mode */
  }
} 

export function saveProgress(key: string, p: Progress, flush = false) {
  if (p.pos >= 60) {
    const tk = key.split('|')[0];
    const del = readContDel();
    if (del[tk]) {
      delete del[tk];
      writeContDel(del);
    }
  }
  useStore.setState((s) => {
    const progress = { ...s.progress, [key]: p };
    return { progress, progressByTitle: indexProgress(progress) };
  });
  if (progressTimer) clearTimeout(progressTimer);
  const write = () => {
    progressTimer = null;
    db.set('progress', useStore.getState().progress);
    if (flush) {
      scheduleRebuild(300);
      syncFlushHook?.();
    }
  };
  if (flush) write();
  else progressTimer = setTimeout(write, 1500);
}

/** The video played to its end: remember it as fully watched even when the player didn't say where it stopped
 *  (MX Player / VLC often report 0 at the end) or how long it was. */
export function markWatched(key: string, pos: number, dur: number, label?: string, more?: boolean) {
  const d = dur > 0 ? dur : Math.max(pos, 1);
  saveProgress(key, { pos: d, dur: d, at: Date.now(), label, more }, true);
}

/** "Not watched" picked by hand: back to the start (newest change wins on your other devices too) */
export function markUnwatched(key: string, label?: string) {
  const d = useStore.getState().progress[key]?.dur ?? 0;
  saveProgress(key, { pos: 0, dur: d, at: Date.now(), label }, true);
}

export function removeProgress(titleKey: string) {
  const del = readContDel();
  del[titleKey] = Date.now();
  writeContDel(del);

  let changed = false;
  useStore.setState((s) => {
    const next: Record<string, Progress> = {};
    for (const [k, v] of Object.entries(s.progress)) {
      if (k === titleKey || k.startsWith(titleKey + '|')) {
        changed = true;
        continue;
      }
      next[k] = v;
    }
    if (!changed) return s;
    // Instant O(1) Netflix-smooth removal: only strip this title from the "Continue watching" row
    // instead of synchronously rebuilding all 29,000+ catalog titles on Smart TVs.
    const rows = s.rows
      .map((r) => (r.id === 'continue' ? { ...r, items: r.items.filter((it) => it.key !== titleKey) } : r))
      .filter((r) => r.id !== 'continue' || r.items.length > 0);
    return { progress: next, progressByTitle: indexProgress(next), rows };
  });
  if (progressTimer) {
    clearTimeout(progressTimer);
    progressTimer = null;
  }
  if (changed) {
    void db.set('progress', useStore.getState().progress);
  }
  syncFlushHook?.();
}

/** Browse a server's folders by hand (Servers → Browse): only plain folder servers can be walked. */
export const canBrowseFolders = (s: ServerEntry) => s.kind === 'h5ai' || s.kind === 'autoindex';
export async function listFolder(s: ServerEntry, dirUrl: string): Promise<DirEntry[]> {
  const list = s.kind === 'h5ai' ? h5aiList : autoindexList;
  return list(ctx(), dirUrl);
}

/** a worker answer kept on the device for `hours` (fewer Cloudflare requests; works offline too) */
async function daily<T>(name: string, hours: number, fetcher: () => Promise<T>): Promise<T> {
  const key = 'janala:daily:' + name;
  try {
    const c = JSON.parse(localStorage.getItem(key) || 'null');
    if (c && Date.now() - c.at < hours * 3600_000) return c.v as T;
  } catch {
    /* nothing saved */
  }
  const v = await fetcher();
  const empty = v == null || (Array.isArray(v) && !v.length);
  if (!empty) {
    try {
      localStorage.setItem(key, JSON.stringify({ at: Date.now(), v }));
    } catch {
      /* storage full */
    }
  }
  return v;
}
