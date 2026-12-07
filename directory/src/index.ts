/**
 * Janala community directory — a tiny, free Cloudflare Worker + D1 database.
 *
 * It only stores PUBLIC server addresses (never sessions/passwords) plus anonymous
 * "works on ISP X" statistics. The cloud can't reach BDIX servers itself, so every
 * app reports what it can reach, and a server becomes "verified" once two different
 * people have confirmed it. This is how a server added in Khulna shows up automatically
 * for a user in Dhaka whose ISP also peers with it.
 */
import { isAllowedServerUrl, isPrivateIPv4, netPolicy, normalizeUrl, serverIdFor, stripSecrets } from '../../packages/core/src/net';
import { manifest, parseExtra, parseId, stremioId, toMeta, toStreams } from '../../packages/core/src/stremio';
import type { Title } from '../../packages/core/src/catalog';
import { titleKey } from '../../packages/core/src/parse';
import type { StreamSource } from '../../packages/core/src/stremio';

interface Env {
  DB: D1Database;
  TMDB_KEY?: string;
  ADMIN_TOKEN?: string;
  SALT?: string;
  /** local testing only: accept 127.0.0.1 links */
  DEV_LOOPBACK?: string;
  /** the static catalog worker (service binding): free files, no database reads */
  CATALOG?: Fetcher;
  /** keys built into the official apps (secret, comma separated); copies built from GitHub have none */
  APP_KEYS?: string;
  /** "count" (default): answer everyone but count unofficial apps · "enforce": refuse them */
  KEY_MODE?: string;
}

/** is this request from an official Janala build? (X-Janala-Key matches one of APP_KEYS) */
function official(req: Request, env: Env): boolean {
  const keys = (env.APP_KEYS ?? '').split(',').map((k) => k.trim()).filter((k) => k.length >= 16);
  if (!keys.length) return true; // not set up yet: nothing to check against
  const k = req.headers.get('X-Janala-Key') ?? new URL(req.url).searchParams.get('k') ?? '';
  return keys.some((x) => timingSafeEqual(k, x));
}

/** API paths only the official apps may use (the website, Stremio, pairing pages, posters and admin stay open) */
const APP_ONLY = /^\/v1\/(whoami|servers|reach|report|meta|trending|export|pair|catalog|channels|hello|posts(?!\/img))(\/|$)/;

const KINDS = new Set(['h5ai', 'autoindex', 'emby', 'jellyfin', 'livetv', 'm3u', 'cms', 'flixhub', 'softin', 'portal']);
const MAX_BODY = 32 * 1024;

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Janala-Key',
  'Access-Control-Max-Age': '86400',
};
const SEC = {
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'no-referrer',
  'X-Frame-Options': 'DENY',
};

function json(data: unknown, status = 200, extra: Record<string, string> = {}) {
  return new Response(JSON.stringify(data), { status, headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS, ...SEC, ...extra } });
}
const err = (status: number, message: string) => json({ error: message }, status);

async function sha(s: string) {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('').slice(0, 32);
}

function clientIp(req: Request) {
  return req.headers.get('CF-Connecting-IP') ?? '0.0.0.0';
}

function cf(req: Request) {
  const c = (req as unknown as { cf?: { asn?: number; asOrganization?: string; country?: string; city?: string; region?: string } }).cf ?? {};
  return { asn: Number(c.asn ?? 0), isp: String(c.asOrganization ?? 'Unknown ISP').slice(0, 80), country: c.country, city: c.city, region: c.region };
}

/** Fixed-window rate limit stored in D1. */
/** Per-isolate limiter for high-volume read endpoints: costs no D1 writes (D1 free tier = 100k rows written/day). */
const memRate = new Map<string, { count: number; reset: number }>();
function limitedMem(key: string, max: number, windowSec: number): boolean {
  const now = Date.now();
  if (memRate.size > 5000) for (const [k, v] of memRate) if (v.reset < now) memRate.delete(k);
  const r = memRate.get(key);
  if (!r || r.reset < now) {
    memRate.set(key, { count: 1, reset: now + windowSec * 1000 });
    return false;
  }
  return ++r.count > max;
}

async function limited(env: Env, key: string, max: number, windowSec: number): Promise<boolean> {
  const now = Math.floor(Date.now() / 1000);
  const row = await env.DB.prepare('SELECT count, reset FROM rate WHERE key = ?').bind(key).first<{ count: number; reset: number }>();
  if (!row || row.reset < now) {
    await env.DB.prepare('INSERT OR REPLACE INTO rate (key, count, reset) VALUES (?, 1, ?)').bind(key, now + windowSec).run();
    return false;
  }
  if (row.count >= max) return true;
  await env.DB.prepare('UPDATE rate SET count = count + 1 WHERE key = ?').bind(key).run();
  return false;
}

async function readJson<T>(req: Request): Promise<T> {
  const len = Number(req.headers.get('Content-Length') ?? 0);
  if (len > MAX_BODY) throw new Error('Body too large');
  const text = await req.text();
  if (text.length > MAX_BODY) throw new Error('Body too large');
  return JSON.parse(text) as T;
}

function cleanText(s: unknown, max: number): string {
  return String(s ?? '')
    .replace(/[<>"'`\\\u0000-\u001f]/g, '')
    .trim()
    .slice(0, max);
}

function timingSafeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

// Tables are created automatically on first use: no manual database setup needed.
const SCHEMA = [
  `CREATE TABLE IF NOT EXISTS reviews ( id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, isp TEXT, rating INTEGER NOT NULL, body TEXT NOT NULL, contact TEXT NOT NULL, contact_key TEXT NOT NULL UNIQUE, status TEXT NOT NULL DEFAULT 'pending', created INTEGER NOT NULL )`,
  `CREATE TABLE IF NOT EXISTS active ( day TEXT NOT NULL, dev TEXT NOT NULL, PRIMARY KEY (day, dev) )`,
  // usage per day and device type, added up from each device's once-a-day report (h0..h23 = minutes in that hour, Bangladesh time)
  `CREATE TABLE IF NOT EXISTS usage ( day TEXT NOT NULL, plat TEXT NOT NULL, devices INTEGER NOT NULL DEFAULT 0, opens INTEGER NOT NULL DEFAULT 0, minutes INTEGER NOT NULL DEFAULT 0, h0 INTEGER NOT NULL DEFAULT 0, h1 INTEGER NOT NULL DEFAULT 0, h2 INTEGER NOT NULL DEFAULT 0, h3 INTEGER NOT NULL DEFAULT 0, h4 INTEGER NOT NULL DEFAULT 0, h5 INTEGER NOT NULL DEFAULT 0, h6 INTEGER NOT NULL DEFAULT 0, h7 INTEGER NOT NULL DEFAULT 0, h8 INTEGER NOT NULL DEFAULT 0, h9 INTEGER NOT NULL DEFAULT 0, h10 INTEGER NOT NULL DEFAULT 0, h11 INTEGER NOT NULL DEFAULT 0, h12 INTEGER NOT NULL DEFAULT 0, h13 INTEGER NOT NULL DEFAULT 0, h14 INTEGER NOT NULL DEFAULT 0, h15 INTEGER NOT NULL DEFAULT 0, h16 INTEGER NOT NULL DEFAULT 0, h17 INTEGER NOT NULL DEFAULT 0, h18 INTEGER NOT NULL DEFAULT 0, h19 INTEGER NOT NULL DEFAULT 0, h20 INTEGER NOT NULL DEFAULT 0, h21 INTEGER NOT NULL DEFAULT 0, h22 INTEGER NOT NULL DEFAULT 0, h23 INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (day, plat) )`,
  // devices per day, kept forever (the per-device 'active' rows are deleted after 90 days); the
  // admin page reads one row per day instead of every device
  `CREATE TABLE IF NOT EXISTS daily_active ( day TEXT PRIMARY KEY, n INTEGER NOT NULL DEFAULT 0 )`,
  // where devices open the app from: one +1 per device per day, totals only (no IP, no device id)
  `CREATE TABLE IF NOT EXISTS geo_daily ( day TEXT NOT NULL, country TEXT NOT NULL, city TEXT NOT NULL, isp TEXT NOT NULL, plat TEXT NOT NULL, n INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (day, country, city, isp, plat) )`,
  // one row per device (random id): which kind of device and model, first and last day seen
  `CREATE TABLE IF NOT EXISTS devices ( dev TEXT PRIMARY KEY, plat TEXT NOT NULL, model TEXT NOT NULL DEFAULT '', first_day TEXT NOT NULL, last_day TEXT NOT NULL )`,
  // division / state per day (Cloudflare's IP region, e.g. "Dhaka Division") — city level at most, never an exact place
  `CREATE TABLE IF NOT EXISTS region_daily ( day TEXT NOT NULL, country TEXT NOT NULL, region TEXT NOT NULL, city TEXT NOT NULL, n INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (day, country, region, city) )`,
  // devices running a copy (no official app key), once a day each
  `CREATE TABLE IF NOT EXISTS unofficial_daily ( day TEXT PRIMARY KEY, n INTEGER NOT NULL DEFAULT 0 )`,
  // announcements: written in the admin page, shown once per device as a popup in every app
  `CREATE TABLE IF NOT EXISTS posts ( id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, body TEXT NOT NULL, image TEXT, button TEXT, link TEXT, copy TEXT, audience TEXT NOT NULL DEFAULT 'all', starts INTEGER NOT NULL, ends INTEGER NOT NULL, active INTEGER NOT NULL DEFAULT 1, created INTEGER NOT NULL )`,
  `CREATE TABLE IF NOT EXISTS post_stats ( id INTEGER NOT NULL, day TEXT NOT NULL, seen INTEGER NOT NULL DEFAULT 0, clicked INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (id, day) )`,
  `CREATE TABLE IF NOT EXISTS downloads ( day TEXT NOT NULL, file TEXT NOT NULL, n INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (day, file) )`,
  `CREATE TABLE IF NOT EXISTS servers ( id          TEXT PRIMARY KEY, url         TEXT NOT NULL UNIQUE, kind        TEXT NOT NULL, name        TEXT NOT NULL, roots       TEXT, status      TEXT NOT NULL DEFAULT 'pending', created_at  INTEGER NOT NULL, verified_at INTEGER, submitter   TEXT, reports     INTEGER NOT NULL DEFAULT 0 )`,
  `CREATE INDEX IF NOT EXISTS servers_status ON servers(status)`,
  `CREATE TABLE IF NOT EXISTS reach ( server_id TEXT NOT NULL, asn       INTEGER NOT NULL, isp       TEXT, ok        INTEGER NOT NULL DEFAULT 0, fail      INTEGER NOT NULL DEFAULT 0, last_ok   INTEGER, PRIMARY KEY (server_id, asn) )`,
  `CREATE TABLE IF NOT EXISTS witness ( server_id TEXT NOT NULL, ip_hash   TEXT NOT NULL, PRIMARY KEY (server_id, ip_hash) )`,
  `CREATE TABLE IF NOT EXISTS rate ( key   TEXT PRIMARY KEY, count INTEGER NOT NULL, reset INTEGER NOT NULL )`,
  `CREATE TABLE IF NOT EXISTS pairs ( code    TEXT PRIMARY KEY, url     TEXT, created INTEGER NOT NULL )`,
  `CREATE TABLE IF NOT EXISTS addon_titles ( key TEXT PRIMARY KEY, type TEXT NOT NULL, title TEXT NOT NULL, year INTEGER, poster TEXT, meta TEXT, cats TEXT NOT NULL DEFAULT '', quality TEXT, added INTEGER NOT NULL, hits INTEGER NOT NULL DEFAULT 0, updated INTEGER NOT NULL )`,
  `CREATE INDEX IF NOT EXISTS addon_titles_new ON addon_titles(type, added DESC)`,
  `CREATE INDEX IF NOT EXISTS addon_titles_hot ON addon_titles(type, hits DESC)`,
  `CREATE TABLE IF NOT EXISTS addon_streams ( key TEXT NOT NULL, server_id TEXT NOT NULL, data TEXT NOT NULL, updated INTEGER NOT NULL, PRIMARY KEY (key, server_id) )`,
  `CREATE INDEX IF NOT EXISTS addon_streams_server ON addon_streams(server_id)`,
  `CREATE TABLE IF NOT EXISTS addon_channels ( server_id TEXT NOT NULL, slug TEXT NOT NULL, name TEXT NOT NULL, logo TEXT, grp TEXT, url TEXT NOT NULL, updated INTEGER NOT NULL, PRIMARY KEY (server_id, slug) )`,
  `CREATE INDEX IF NOT EXISTS addon_channels_slug ON addon_channels(slug)`,
  `CREATE TABLE IF NOT EXISTS resp_cache ( key TEXT PRIMARY KEY, body TEXT NOT NULL, expires INTEGER NOT NULL )`,
];

// ── Response cache ──────────────────────────────────────────────────────────────
// D1's free tier allows 5M row reads a day. One catalog page scans the whole titles table
// (thousands of rows), and every app start / Stremio home asks for dozens of them, so the
// quota ran out and every catalog failed. Now a finished answer is kept (memory, then one
// D1 row) and re-built at most once per TTL: a hit costs 1 row read instead of thousands.
const memCache = new Map<string, { body: string; exp: number }>();
const inflight = new Map<string, Promise<string>>();
async function cachedJson(env: Env, key: string, ttlSec: number, make: () => Promise<unknown>, headers: Record<string, string> = {}): Promise<Response> {
  const send = (body: string) => new Response(body, { headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS, ...SEC, ...headers } });
  const now = Date.now();
  const m = memCache.get(key);
  if (m && m.exp > now) return send(m.body);
  const keep = (body: string, exp: number) => {
    if (memCache.size > 3000) for (const [k, v] of memCache) if (v.exp < now) memCache.delete(k);
    if (memCache.size > 3000) memCache.clear();
    memCache.set(key, { body, exp });
  };
  let row: { body: string; expires: number } | null = null;
  try {
    row = await env.DB.prepare('SELECT body, expires FROM resp_cache WHERE key = ?').bind(key).first<{ body: string; expires: number }>();
    // big answers are stored in parts (a D1 row holds at most ~2 MB)
    const parts = row ? /^~parts:(\d+)$/.exec(row.body) : null;
    if (row && parts) {
      const n = Number(parts[1]);
      const keys = Array.from({ length: n }, (_, i) => `${key}#${i}`);
      const q = await env.DB.prepare(`SELECT key, body FROM resp_cache WHERE key IN (${keys.map(() => '?').join(',')})`).bind(...keys).all<{ key: string; body: string }>();
      const got = new Map((q.results ?? []).map((r) => [r.key, r.body]));
      row = keys.every((k) => got.has(k)) ? { body: keys.map((k) => got.get(k)).join(''), expires: row.expires } : null;
    }
  } catch {
    /* quota used up: fall through, an older copy in memory may still answer */
  }
  if (row && row.expires > now) {
    keep(row.body, row.expires);
    return send(row.body);
  }
  // coalesce concurrent cache misses in this isolate so bursts run only one D1 rebuild
  let pending = inflight.get(key);
  if (!pending) {
    pending = (async () => {
      const body = JSON.stringify(await make());
      const exp = Date.now() + ttlSec * 1000;
      keep(body, exp);
      const PART = 900_000;
      const put = (k: string, b: string) => env.DB.prepare('INSERT OR REPLACE INTO resp_cache (key, body, expires) VALUES (?, ?, ?)').bind(k, b, exp);
      const stmts =
        body.length <= PART
          ? [put(key, body)]
          : [
              ...Array.from({ length: Math.ceil(body.length / PART) }, (_, i) => put(`${key}#${i}`, body.slice(i * PART, (i + 1) * PART))),
              put(key, `~parts:${Math.ceil(body.length / PART)}`),
            ];
      await env.DB.batch(stmts).catch(() => {});
      return body;
    })().finally(() => {
      inflight.delete(key);
    });
    inflight.set(key, pending);
  }
  try {
    return send(await pending);
  } catch (e) {
    // database refused (e.g. daily limit): an expired copy is far better than an empty app
    const old = row?.body ?? m?.body;
    if (old) return send(old);
    throw e;
  }
}
// The tables already exist in production; this only matters on a fresh database. If it fails (e.g. the
// D1 free tier's daily write limit is used up, which also refuses this batch) reads must keep working,
// so a failure never blocks the request — it's retried a minute later.
let schemaReady: Promise<unknown> | null = null;
let schemaFailedAt = 0;
function ensureSchema(env: Env) {
  if (!schemaReady && Date.now() - schemaFailedAt > 60_000)
    schemaReady = env.DB.batch(SCHEMA.map((q) => env.DB.prepare(q))).catch(() => {
      schemaReady = null;
      schemaFailedAt = Date.now();
    });
  return schemaReady ?? Promise.resolve();
}

// ── handlers ─────────────────────────────────────────────────────────────────

// every app start asks for this: built at most once per 10 minutes
const listServers = (env: Env) => cachedJson(env, 'servers', 600, () => buildServers(env), { 'Cache-Control': 'public, max-age=300' });

async function buildServers(env: Env) {
  const rows = await env.DB.prepare(
    `SELECT s.id, s.url, s.kind, s.name, s.roots, s.status, s.created_at,
            (SELECT json_group_array(json_object('asn', r.asn, 'isp', r.isp, 'ok', r.ok, 'fail', r.fail, 'lastOk', r.last_ok))
               FROM reach r WHERE r.server_id = s.id) AS reach
       FROM servers s WHERE s.status != 'blocked' AND s.reports < 10
       ORDER BY s.status = 'verified' DESC, s.created_at DESC LIMIT 2000`,
  ).all<{ id: string; url: string; kind: string; name: string; roots: string | null; status: string; created_at: number; reach: string }>();
  const servers = rows.results.map((r) => ({
    id: r.id,
    url: r.url,
    kind: r.kind,
    name: r.name,
    roots: r.roots ? JSON.parse(r.roots) : undefined,
    verified: r.status === 'verified',
    addedAt: r.created_at,
    reach: JSON.parse(r.reach || '[]'),
  }));
  return { servers, updatedAt: Date.now() };
}

async function addServer(req: Request, env: Env) {
  const ip = clientIp(req);
  if (await limited(env, 'add:' + ip, 30, 86400)) return err(429, 'Too many submissions today');
  const body = await readJson<{ url?: string; kind?: string; name?: string; roots?: string[] }>(req);
  if (!body.url || !body.kind || !KINDS.has(body.kind)) return err(400, 'url and a valid kind are required');
  let url: string;
  try {
    url = stripSecrets(normalizeUrl(body.url));
  } catch {
    return err(400, 'Invalid URL');
  }
  if (!isAllowedServerUrl(url)) return err(400, 'This address is not allowed');
  const roots = Array.isArray(body.roots)
    ? body.roots.filter((r) => typeof r === 'string' && r.startsWith('/') && r.length < 300 && !r.includes('..')).slice(0, 50)
    : [];
  const id = serverIdFor(url);
  const name = cleanText(body.name, 60) || new URL(url).host;
  const submitter = await sha((env.SALT ?? '') + ip);
  const existing = await env.DB.prepare('SELECT id, roots FROM servers WHERE id = ?').bind(id).first<{ id: string; roots: string | null }>();
  if (existing) {
    // merge newly discovered sub-folders
    const merged = [...new Set([...(existing.roots ? (JSON.parse(existing.roots) as string[]) : []), ...roots])].slice(0, 80);
    await env.DB.prepare('UPDATE servers SET roots = ? WHERE id = ?').bind(merged.length ? JSON.stringify(merged) : null, id).run();
    return json({ id, status: 'exists' });
  }
  await env.DB.prepare('INSERT INTO servers (id, url, kind, name, roots, status, created_at, submitter) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
    .bind(id, url, body.kind, name, roots.length ? JSON.stringify(roots) : null, 'pending', Date.now(), submitter)
    .run();
  // the submitter could reach it → first witness
  await env.DB.prepare('INSERT OR IGNORE INTO witness (server_id, ip_hash) VALUES (?, ?)').bind(id, submitter).run();
  return json({ id, status: 'pending' }, 201);
}

async function reportReach(req: Request, env: Env) {
  const ip = clientIp(req);
  if (await limited(env, 'reach:' + ip, 60, 3600)) return err(429, 'Slow down');
  const { asn, isp } = cf(req);
  const body = await readJson<{ results?: { id: string; ok: boolean; kind?: string }[] }>(req);
  const results = (body.results ?? []).filter((r) => typeof r.id === 'string' && r.id.length < 20).slice(0, 300);
  if (!results.length) return json({ ok: true });
  const ipHash = await sha((env.SALT ?? '') + ip);
  const now = Date.now();
  const stmts: D1PreparedStatement[] = [];
  for (const r of results) {
    stmts.push(
      env.DB.prepare(
        `INSERT INTO reach (server_id, asn, isp, ok, fail, last_ok) SELECT ?, ?, ?, ?, ?, ? WHERE EXISTS (SELECT 1 FROM servers WHERE id = ?)
         ON CONFLICT(server_id, asn) DO UPDATE SET ok = ok + excluded.ok, fail = fail + excluded.fail, last_ok = COALESCE(excluded.last_ok, last_ok), isp = excluded.isp`,
      ).bind(r.id, asn, isp, r.ok ? 1 : 0, r.ok ? 0 : 1, r.ok ? now : null, r.id),
    );
    if (r.ok)
      stmts.push(
        env.DB.prepare('INSERT OR IGNORE INTO witness (server_id, ip_hash) SELECT ?, ? WHERE EXISTS (SELECT 1 FROM servers WHERE id = ? AND (? IS NULL OR kind = ?))').bind(
          r.id,
          ipHash,
          r.id,
          r.kind ?? null,
          r.kind ?? null,
        ),
      );
  }
  stmts.push(
    env.DB.prepare(
      `UPDATE servers SET status = 'verified', verified_at = ? WHERE status = 'pending' AND (SELECT COUNT(*) FROM witness w WHERE w.server_id = servers.id) >= 2`,
    ).bind(now),
  );
  await env.DB.batch(stmts);
  return json({ ok: true });
}

async function report(req: Request, env: Env) {
  const ip = clientIp(req);
  if (await limited(env, 'report:' + ip, 20, 86400)) return err(429, 'Too many reports');
  const body = await readJson<{ id?: string; reason?: string }>(req);
  if (!body.id) return err(400, 'id required');
  await env.DB.prepare('UPDATE servers SET reports = reports + 1 WHERE id = ?').bind(String(body.id).slice(0, 20)).run();
  return json({ ok: true });
}

// ── TMDB proxy (keeps the key secret, caches at the edge) ────────────────────
async function tmdb(env: Env, path: string, params: Record<string, string>) {
  if (!env.TMDB_KEY) throw new Error('TMDB not configured');
  const u = new URL('https://api.themoviedb.org/3/' + path);
  for (const [k, v] of Object.entries(params)) u.searchParams.set(k, v);
  const bearer = env.TMDB_KEY.length > 40;
  if (!bearer) u.searchParams.set('api_key', env.TMDB_KEY);
  const res = await fetch(u.toString(), {
    headers: bearer ? { Authorization: `Bearer ${env.TMDB_KEY}`, Accept: 'application/json' } : { Accept: 'application/json' },
    cf: { cacheTtl: 86400 * 7, cacheEverything: true },
  } as RequestInit);
  if (!res.ok) throw new Error('TMDB ' + res.status);
  return res.json() as Promise<any>;
}

const IMG = 'https://image.tmdb.org/t/p/';
const GENRES: Record<number, string> = {
  28: 'Action', 12: 'Adventure', 16: 'Animation', 35: 'Comedy', 80: 'Crime', 99: 'Documentary', 18: 'Drama', 10751: 'Family', 14: 'Fantasy',
  36: 'History', 27: 'Horror', 10402: 'Music', 9648: 'Mystery', 10749: 'Romance', 878: 'Science Fiction', 53: 'Thriller', 10752: 'War', 37: 'Western',
  10759: 'Action', 10765: 'Sci-Fi & Fantasy', 10762: 'Family', 10768: 'War',
};

function shapeMeta(r: any, type: string) {
  return {
    tmdbId: r.id,
    title: r.title ?? r.name,
    year: Number((r.release_date ?? r.first_air_date ?? '').slice(0, 4)) || undefined,
    poster: r.poster_path ? IMG + 'w342' + r.poster_path : undefined,
    backdrop: r.backdrop_path ? IMG + 'w1280' + r.backdrop_path : undefined,
    overview: r.overview ? String(r.overview).slice(0, 600) : undefined,
    rating: r.vote_average ? Math.round(r.vote_average * 10) / 10 : undefined,
    genres: (r.genre_ids ?? []).map((g: number) => GENRES[g]).filter(Boolean),
    type,
  };
}

async function meta(req: Request, env: Env) {
  const u = new URL(req.url);
  const q = cleanText(u.searchParams.get('q'), 120);
  const y = u.searchParams.get('y') ?? '';
  const t = u.searchParams.get('t') === 'series' ? 'tv' : 'movie';
  if (!q) return err(400, 'q required');
  if (limitedMem('meta:' + clientIp(req), 3000, 3600)) return err(429, 'Slow down');
  const params: Record<string, string> = { query: q, include_adult: 'false' };
  if (/^\d{4}$/.test(y)) params[t === 'tv' ? 'first_air_date_year' : 'year'] = y;
  const cache = (caches as unknown as { default: Cache }).default;
  const ck = new Request(`https://meta.cache/${t}/${encodeURIComponent(q.toLowerCase())}/${y}`);
  const hit = await cache.match(ck);
  if (hit) return new Response(hit.body, hit);
  let res: Response;
  try {
    let data = await tmdb(env, `search/${t}`, params);
    if (!data.results?.length && params.year) {
      delete params.year;
      data = await tmdb(env, `search/${t}`, params);
    }
    const r = data.results?.[0];
    res = json(r ? shapeMeta(r, t) : null, 200, { 'Cache-Control': 'public, max-age=604800' });
  } catch {
    res = json(null, 200, { 'Cache-Control': 'public, max-age=3600' });
  }
  await cache.put(ck, res.clone());
  return res;
}

async function trending(env: Env) {
  const [m, tv] = await Promise.all([tmdb(env, 'trending/movie/week', {}), tmdb(env, 'trending/tv/week', {})]);
  const items = [...(m.results ?? []).map((r: any) => shapeMeta(r, 'movie')), ...(tv.results ?? []).map((r: any) => shapeMeta(r, 'tv'))];
  return json({ items }, 200, { 'Cache-Control': 'public, max-age=21600' });
}

// ── TV ⇄ phone pairing ──────────────────────────────────────────────────────
async function newPair(req: Request, env: Env) {
  if (await limited(env, 'pair:' + clientIp(req), 30, 3600)) return err(429, 'Slow down');
  const code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 900000 + 100000);
  await env.DB.prepare('INSERT OR REPLACE INTO pairs (code, url, created) VALUES (?, NULL, ?)').bind(code, Date.now()).run();
  return json({ code, expiresIn: 600 });
}

async function getPair(env: Env, code: string) {
  const row = await env.DB.prepare('SELECT url, created FROM pairs WHERE code = ?').bind(code).first<{ url: string | null; created: number }>();
  if (!row || Date.now() - row.created > 600_000) return err(404, 'Code expired');
  if (row.url) await env.DB.prepare('DELETE FROM pairs WHERE code = ?').bind(code).run();
  return json({ url: row.url });
}

async function setPair(req: Request, env: Env, code: string) {
  if (await limited(env, 'pairset:' + clientIp(req), 20, 3600)) return pairPage(code, 'Too many tries, wait a bit.');
  const form = await req.formData();
  let url = String(form.get('url') ?? '');
  try {
    url = normalizeUrl(url); // the session (if any) is kept: it goes only to this user's TV, and is deleted after delivery
  } catch {
    return pairPage(code, 'That does not look like a link.');
  }
  if (!isAllowedServerUrl(url)) return pairPage(code, 'This address is not allowed.');
  const res = await env.DB.prepare('UPDATE pairs SET url = ? WHERE code = ? AND created > ?').bind(url, code, Date.now() - 600_000).run();
  return pairPage(code, res.meta.changes ? 'ok' : 'This code has expired. Look at your TV for a new one.');
}

function pairPage(code: string, msg = '') {
  const ok = msg === 'ok';
  const html = `<!doctype html><html lang="bn"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Janala — Add server to TV</title><style>
body{margin:0;font-family:system-ui,'Hind Siliguri',sans-serif;background:#0b0b10;color:#f5f5f7;display:grid;place-items:center;min-height:100vh}
main{width:min(92vw,420px);background:#16161d;border:1px solid #2a2a35;border-radius:20px;padding:28px}
h1{font-size:22px;margin:0 0 6px}p{color:#a1a1aa;margin:0 0 18px;line-height:1.6}
input{width:100%;box-sizing:border-box;font-size:18px;padding:14px;border-radius:12px;border:1px solid #333;background:#0b0b10;color:#fff}
button{margin-top:14px;width:100%;font-size:18px;padding:14px;border:0;border-radius:12px;background:#e50914;color:#fff;font-weight:600}
.code{font-size:28px;letter-spacing:6px;font-weight:700;color:#fff}.msg{margin-top:14px;color:#fca5a5}.ok{color:#86efac;font-size:20px}
</style></head><body><main>
${ok ? `<h1 class="ok">✓ পাঠানো হয়েছে!</h1><p>আপনার টিভিতে কয়েক সেকেন্ডের মধ্যে সার্ভারটি যুক্ত হবে। এই পেজ বন্ধ করে দিন।<br>Sent! Your TV will add it in a few seconds.</p>` : `
<h1>টিভিতে সার্ভার যোগ করুন</h1><p>Add a server to your TV. Code: <span class="code">${code}</span></p>
<form method="post"><input name="url" inputmode="url" autocomplete="off" placeholder="http://172.16.50.4" required autofocus>
<button type="submit">টিভিতে পাঠান · Send to TV</button></form>${msg ? `<div class="msg">${msg}</div>` : ''}`}
</main></body></html>`;
  return new Response(html, {
    headers: { 'Content-Type': 'text/html; charset=utf-8', ...SEC, 'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'" },
  });
}

// ── admin (moderation) ───────────────────────────────────────────────────────
// ── Website reviews (moderated) ─────────────────────────────────────────────────
// Anyone can send one review with an email, a BD mobile number or a Facebook link. The contact is
// never published: it only lets the owner check the person is real, and keeps it to one review each.
function parseContact(raw: unknown): { show: string; key: string } | null {
  const c = String(raw ?? '').trim().slice(0, 200);
  if (/^[^\s@<>"']{1,64}@[^\s@<>"']{1,190}\.[a-z]{2,}$/i.test(c)) return { show: c, key: 'e:' + c.toLowerCase() };
  const digits = c.replace(/[\s-]/g, '');
  const m = digits.match(/^(?:\+?88)?(01[3-9]\d{8})$/);
  if (m) return { show: m[1], key: 'p:' + m[1] };
  try {
    const u = new URL(/^https?:\/\//i.test(c) ? c : 'https://' + c);
    const host = u.hostname.toLowerCase().replace(/^(www|m|web|mbasic)\./, '');
    if (['facebook.com', 'fb.com'].includes(host) && u.pathname.length > 1) {
      const id = u.pathname === '/profile.php' ? 'id=' + (u.searchParams.get('id') ?? '') : u.pathname.replace(/\/+$/, '').toLowerCase();
      if (id.length > 3) return { show: `https://facebook.com${u.pathname}${u.pathname === '/profile.php' ? u.search : ''}`, key: 'f:' + id };
    }
  } catch {
    /* not a link */
  }
  return null;
}

async function addReview(req: Request, env: Env) {
  const b = await readJson<{ name?: string; isp?: string; rating?: number; text?: string; contact?: string; website?: string }>(req);
  if (b.website) return json({ ok: true }); // honeypot: bots fill every field
  const name = cleanText(b.name, 40);
  const text = cleanText(b.text, 600);
  const rating = Math.round(Number(b.rating));
  const contact = parseContact(b.contact);
  if (name.length < 2) return err(400, 'name');
  if (!(rating >= 1 && rating <= 5)) return err(400, 'rating');
  if (text.length < 5) return err(400, 'text');
  if (!contact) return err(400, 'contact');
  const ipKey = await sha((env.SALT ?? '') + clientIp(req));
  if (await limited(env, 'rev:' + ipKey, 5, 86400)) return err(429, 'Too many reviews today');
  const key = await sha((env.SALT ?? '') + contact.key);
  const r = await env.DB.prepare('INSERT OR IGNORE INTO reviews (name, isp, rating, body, contact, contact_key, status, created) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
    .bind(name, cleanText(b.isp, 60) || null, rating, text, contact.show, key, 'pending', Date.now())
    .run();
  if (!r.meta.changes) return err(409, 'already');
  return json({ ok: true });
}

const listReviews = (env: Env) =>
  cachedJson(
    env,
    'reviews',
    600,
    async () => {
      const rows = await env.DB.prepare(`SELECT id, name, isp, rating, body, created FROM reviews WHERE status = 'approved' ORDER BY created DESC LIMIT 60`).all();
      const agg = await env.DB.prepare(`SELECT COUNT(*) AS n, AVG(rating) AS avg FROM reviews WHERE status = 'approved'`).first<{ n: number; avg: number | null }>();
      return { reviews: rows.results, count: agg?.n ?? 0, average: agg?.avg ? Math.round(agg.avg * 10) / 10 : null };
    },
    { 'Cache-Control': 'public, max-age=120' },
  );

/** Daily active devices: the app sends a random id once a day; nothing else about the device. */
const PLATS = new Set(['android', 'android-tv', 'tizen', 'webos', 'pc', 'web', 'next']);
const HOURS = ['h0', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'h7', 'h8', 'h9', 'h10', 'h11', 'h12', 'h13', 'h14', 'h15', 'h16', 'h17', 'h18', 'h19', 'h20', 'h21', 'h22', 'h23'].join(', ');
const usageSql =
  `INSERT INTO usage (day, plat, devices, opens, minutes, ${HOURS}) VALUES (?, ?, 1, ?, ?, ${Array(24).fill('?').join(', ')})
   ON CONFLICT(day, plat) DO UPDATE SET devices = devices + 1, opens = opens + excluded.opens, minutes = minutes + excluded.minutes, ` +
  ['h0', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'h7', 'h8', 'h9', 'h10', 'h11', 'h12', 'h13', 'h14', 'h15', 'h16', 'h17', 'h18', 'h19', 'h20', 'h21', 'h22', 'h23'].map((h) => `${h} = ${h} + excluded.${h}`).join(', ');

/** Once a day per device: "used today" + yesterday's totals (opens, minutes, minutes per hour). No ids of
 *  what was watched, no IP. Each report is added into one row per day and device type: one write. */
async function hello(req: Request, env: Env) {
  const b = await readJson<{ dev?: string; plat?: string; model?: string; usage?: { day?: string; opens?: number; minutes?: number; hours?: number[] }[] }>(req);
  const dev = String(b.dev ?? '');
  if (!/^[a-f0-9]{16,40}$/.test(dev)) return err(400, 'dev');
  if (limitedMem('hello:' + clientIp(req), 200, 3600)) return err(429, 'Slow down');
  const day = new Date(Date.now() + 6 * 3600_000).toISOString().slice(0, 10); // Bangladesh day
  const plat = PLATS.has(String(b.plat)) ? String(b.plat) : 'web';
  const n = (v: unknown, max: number) => Math.max(0, Math.min(max, Math.round(Number(v) || 0)));
  // device model as the app reports it ("Xiaomi Redmi Note 8", "Samsung TV UA43T5300"); letters, digits, a few marks
  const model = String(b.model ?? '')
    .replace(/[^\w .()+\-/]/g, '')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 48);
  // first hello of the day from this device → count it in daily_active
  const first = await env.DB.prepare('INSERT OR IGNORE INTO active (day, dev) VALUES (?, ?)').bind(day, dev).run();
  const stmts: D1PreparedStatement[] = [];
  const off = official(req, env);
  // no key = a copy, or an official app from before the keys: still counted, and also tallied
  // here so the owner sees how many there are before switching to "enforce"
  if (first.meta.changes && !off) stmts.push(env.DB.prepare('INSERT INTO unofficial_daily (day, n) VALUES (?, 1) ON CONFLICT(day) DO UPDATE SET n = n + 1').bind(day));
  if (first.meta.changes) {
    stmts.push(env.DB.prepare('INSERT INTO daily_active (day, n) VALUES (?, 1) ON CONFLICT(day) DO UPDATE SET n = n + 1').bind(day));
    stmts.push(
      env.DB.prepare(
        "INSERT INTO devices (dev, plat, model, first_day, last_day) VALUES (?, ?, ?, ?, ?) ON CONFLICT(dev) DO UPDATE SET plat = excluded.plat, model = CASE WHEN excluded.model <> '' THEN excluded.model ELSE devices.model END, last_day = excluded.last_day",
      ).bind(dev, plat, model, day, day),
    );
    const g = cf(req);
    stmts.push(
      env.DB.prepare('INSERT INTO geo_daily (day, country, city, isp, plat, n) VALUES (?, ?, ?, ?, ?, 1) ON CONFLICT(day, country, city, isp, plat) DO UPDATE SET n = n + 1').bind(
        day,
        String(g.country ?? '??').slice(0, 2),
        String(g.city ?? '').slice(0, 60),
        g.isp,
        plat,
      ),
    );
    stmts.push(
      env.DB.prepare('INSERT INTO region_daily (day, country, region, city, n) VALUES (?, ?, ?, ?, 1) ON CONFLICT(day, country, region, city) DO UPDATE SET n = n + 1').bind(
        day,
        String(g.country ?? '??').slice(0, 2),
        String(g.region ?? '').slice(0, 60),
        String(g.city ?? '').slice(0, 60),
      ),
    );
  }
  for (const u of (Array.isArray(b.usage) ? b.usage : []).slice(0, 7)) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(String(u.day)) || String(u.day) >= day) continue;
    const hours = Array.from({ length: 24 }, (_, i) => n(Array.isArray(u.hours) ? u.hours[i] : 0, 60));
    stmts.push(env.DB.prepare(usageSql).bind(u.day, plat, n(u.opens, 300), n(u.minutes, 1440), ...hours));
  }
  if (stmts.length) await env.DB.batch(stmts);
  return json({ ok: true });
}

/** the website counts a download (APK, PC zip); called by the site worker */
async function countDownload(req: Request, env: Env) {
  const b = await readJson<{ file?: string }>(req);
  const file = String(b.file ?? '');
  if (!/^[\w.-]{3,60}\.(apk|zip|wgt|ipk|exe)$/.test(file)) return err(400, 'file');
  if (limitedMem('dl:' + clientIp(req), 3000, 3600)) return err(429, 'Slow down');
  const day = new Date(Date.now() + 6 * 3600_000).toISOString().slice(0, 10);
  await env.DB.prepare('INSERT INTO downloads (day, file, n) VALUES (?, ?, 1) ON CONFLICT(day, file) DO UPDATE SET n = n + 1').bind(day, file).run();
  return json({ ok: true });
}


// ── Announcements ─────────────────────────────────────────────────────────────
type PostRow = { id: number; title: string; body: string; image: string | null; button: string | null; link: string | null; copy: string | null; audience: string; starts: number; ends: number };
let postsMem: { at: number; rows: unknown[] } | null = null;
/** GET /v1/posts — the active announcements (no images inline). Edge-cached 5 min + 5 min in memory,
 *  so thousands of app starts cost a handful of database reads. */
async function listPosts(req: Request, env: Env) {
  const now = Date.now();
  if (!postsMem || now - postsMem.at > 300_000) {
    const r = await env.DB.prepare('SELECT id, title, body, image IS NOT NULL AS img, button, link, copy, audience, starts, ends FROM posts WHERE active = 1 AND ends > ? ORDER BY id DESC LIMIT 5').bind(now).all();
    postsMem = { at: now, rows: r.results };
  }
  return json({ posts: postsMem.rows }, 200, { 'Cache-Control': 'public, max-age=300' });
}
async function postImage(env: Env, id: number) {
  const r = await env.DB.prepare('SELECT image FROM posts WHERE id = ?').bind(id).first<{ image: string | null }>();
  const m = r?.image?.match(/^data:(image\/(?:jpeg|png|webp));base64,(.+)$/);
  if (!m) return err(404, 'No picture');
  const bin = Uri8(m[2]);
  return new Response(bin, { headers: { 'Content-Type': m[1], 'Cache-Control': 'public, max-age=604800, immutable', ...CORS } });
}
function Uri8(b64: string) {
  const s = atob(b64);
  const out = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
  return out;
}
/** POST /v1/posts/ev {id, ev: 'seen' | 'click'} — counted per day (one write each) */
async function postEvent(req: Request, env: Env) {
  const b = await readJson<{ id?: number; ev?: string }>(req);
  const id = Number(b.id);
  if (!Number.isInteger(id) || id <= 0 || (b.ev !== 'seen' && b.ev !== 'click')) return err(400, 'bad event');
  if (limitedMem('pev:' + clientIp(req), 60, 3600)) return err(429, 'Slow down');
  const day = new Date(Date.now() + 6 * 3600_000).toISOString().slice(0, 10);
  const col = b.ev === 'seen' ? 'seen' : 'clicked';
  await env.DB.prepare(`INSERT INTO post_stats (id, day, ${col}) VALUES (?, ?, 1) ON CONFLICT(id, day) DO UPDATE SET ${col} = ${col} + 1`).bind(id, day).run();
  return json({ ok: true });
}
/** admin: list / create / stop / delete */
async function adminPosts(req: Request, env: Env, path: string) {
  if (req.method === 'GET') {
    const [posts, stats] = await env.DB.batch([
      env.DB.prepare('SELECT id, title, body, image IS NOT NULL AS img, button, link, copy, audience, starts, ends, active, created FROM posts ORDER BY id DESC LIMIT 100'),
      env.DB.prepare('SELECT id, SUM(seen) AS seen, SUM(clicked) AS clicked FROM post_stats GROUP BY id'),
    ]);
    return json({ posts: posts.results, stats: stats.results });
  }
  const m = path.match(/^\/v1\/admin\/posts\/(\d+)$/);
  if (m && req.method === 'DELETE') {
    await env.DB.batch([env.DB.prepare('DELETE FROM posts WHERE id = ?').bind(Number(m[1])), env.DB.prepare('DELETE FROM post_stats WHERE id = ?').bind(Number(m[1]))]);
    postsMem = null;
    return json({ ok: true });
  }
  if (m && req.method === 'POST') {
    const b = await readJsonBig<{ active?: boolean }>(req);
    await env.DB.prepare('UPDATE posts SET active = ? WHERE id = ?').bind(b.active ? 1 : 0, Number(m[1])).run();
    postsMem = null;
    return json({ ok: true });
  }
  if (path === '/v1/admin/posts' && req.method === 'POST') {
    const b = await readJsonBig<Partial<PostRow>>(req);
    const str = (v: unknown, max: number) => String(v ?? '').trim().slice(0, max);
    const title = str(b.title, 120), body = str(b.body, 2000);
    if (!title && !body) return err(400, 'Write a title or text');
    const image = b.image && /^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/.test(b.image) && b.image.length < 400_000 ? b.image : null;
    const link = str(b.link, 500);
    if (link && !/^(https?:\/\/|tel:)/i.test(link)) return err(400, 'The link must start with https:// or tel:');
    const aud = str(b.audience, 60).split(',').filter((x) => ['all', 'phone', 'tv', 'next', 'pc'].includes(x)).join(',') || 'all';
    const now = Date.now();
    const starts = Number(b.starts) > 0 ? Number(b.starts) : now;
    const ends = Number(b.ends) > starts ? Number(b.ends) : starts + 7 * 86400_000;
    const r = await env.DB.prepare('INSERT INTO posts (title, body, image, button, link, copy, audience, starts, ends, active, created) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?) RETURNING id')
      .bind(title, body, image, str(b.button, 40) || null, link || null, str(b.copy, 60) || null, aud, starts, ends, now)
      .first<{ id: number }>();
    postsMem = null;
    return json({ ok: true, id: r?.id });
  }
  return err(404, 'Not found');
}
async function readJsonBig<T>(req: Request): Promise<T> {
  const text = await req.text();
  if (text.length > 600_000) throw new Error('Too large (picture too big?)');
  return JSON.parse(text || '{}') as T;
}

async function admin(req: Request, env: Env, path: string) {
  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  if (!env.ADMIN_TOKEN || env.ADMIN_TOKEN.length < 24 || !timingSafeEqual(token, env.ADMIN_TOKEN)) return err(401, 'Unauthorized');
  if (path === '/v1/admin/posts' || path.startsWith('/v1/admin/posts/')) return await adminPosts(req, env, path);
  if (req.method === 'GET' && path === '/v1/admin/servers') {
    const status = new URL(req.url).searchParams.get('status') ?? 'pending';
    const rows = await env.DB.prepare('SELECT * FROM servers WHERE status = ? ORDER BY reports DESC, created_at DESC LIMIT 500').bind(status).all();
    return json(rows.results);
  }
  const m = path.match(/^\/v1\/admin\/servers\/([a-z0-9]{1,20})$/);
  if (req.method === 'POST' && m) {
    const body = await readJson<{ status?: string; name?: string }>(req);
    if (body.status && !['pending', 'verified', 'blocked'].includes(body.status)) return err(400, 'bad status');
    if (body.status) await env.DB.prepare('UPDATE servers SET status = ?, reports = 0 WHERE id = ?').bind(body.status, m[1]).run();
    if (body.name) await env.DB.prepare('UPDATE servers SET name = ? WHERE id = ?').bind(cleanText(body.name, 60), m[1]).run();
    return json({ ok: true });
  }
  if (req.method === 'GET' && path === '/v1/admin/reviews') {
    const status = new URL(req.url).searchParams.get('status') ?? 'pending';
    const rows = await env.DB.prepare('SELECT id, name, isp, rating, body, contact, status, created FROM reviews WHERE status = ? ORDER BY created DESC LIMIT 300').bind(status).all();
    return json(rows.results);
  }
  const rv = path.match(/^\/v1\/admin\/reviews\/(\d{1,10})$/);
  if (req.method === 'POST' && rv) {
    const body = await readJson<{ status?: string }>(req);
    if (body.status === 'delete') await env.DB.prepare('DELETE FROM reviews WHERE id = ?').bind(Number(rv[1])).run();
    else if (['pending', 'approved', 'rejected'].includes(String(body.status))) await env.DB.prepare('UPDATE reviews SET status = ? WHERE id = ?').bind(body.status, Number(rv[1])).run();
    else return err(400, 'bad status');
    return json({ ok: true });
  }
  if (req.method === 'GET' && path === '/v1/admin/stats') {
    // everything since launch, one small row per day (the page picks the range and groups by day/week/month)
    const have = await env.DB.prepare('SELECT COUNT(*) AS n FROM daily_active').first<{ n: number }>();
    // fill any day the summary is missing (e.g. it started mid-day) from the device rows we still have
    const first = await env.DB.prepare('SELECT MIN(day) AS d FROM daily_active').first<{ d: string | null }>();
    const oldest = await env.DB.prepare('SELECT MIN(day) AS d FROM active').first<{ d: string | null }>();
    if (!have?.n || (oldest?.d && (!first?.d || oldest.d < first.d)))
      await env.DB.prepare('INSERT OR REPLACE INTO daily_active (day, n) SELECT day, COUNT(*) FROM active GROUP BY day').run();
    const ago = (d: number) => new Date(Date.now() + 6 * 3600_000 - d * 86400_000).toISOString().slice(0, 10);
    const [days, rev, usage, dl, geo, devs, regions, unoff] = await env.DB.batch([
      env.DB.prepare('SELECT day, n AS devices FROM daily_active ORDER BY day'),
      env.DB.prepare('SELECT status, COUNT(*) AS n FROM reviews GROUP BY status'),
      env.DB.prepare('SELECT * FROM usage ORDER BY day'),
      env.DB.prepare('SELECT day, file, n FROM downloads ORDER BY day'),
      // where devices open the app from (one +1 per device per day; the page sums the chosen range)
      env.DB.prepare('SELECT day, country, city, isp, plat, n FROM geo_daily ORDER BY day'),
      // device list: every model with how many devices ever, and how many were seen in the last 7 / 30 days
      env.DB.prepare(
        'SELECT plat, model, COUNT(*) AS n, SUM(last_day >= ?) AS d7, SUM(last_day >= ?) AS d30, MIN(first_day) AS first, MAX(last_day) AS last FROM devices GROUP BY plat, model ORDER BY n DESC LIMIT 500',
      ).bind(ago(6), ago(29)),
      env.DB.prepare('SELECT day, country, region, city, n FROM region_daily ORDER BY day'),
      env.DB.prepare('SELECT day, n FROM unofficial_daily ORDER BY day'),
    ]);
    return json({ at: Date.now(), days: days.results, reviews: rev.results, usage: usage.results, downloads: dl.results, geo: geo.results, devices: devs.results, regions: regions.results, unofficial: unoff.results, keyMode: env.KEY_MODE === 'enforce' ? 'enforce' : 'count' });
  }
  return err(404, 'Not found');
}

// ── Nationwide Stremio addon ───────────────────────────────────────────────────────────────
// A server's catalog is the same for everyone; only who can reach it differs. Janala PC apps
// anywhere upload what each server has (newest titles + playable links). A Stremio user on any
// ISP gets every server's titles, minus servers known not to work from their ISP (reach table).
interface UpTitle {
  key: string;
  title: string;
  year?: number;
  type: 'movie' | 'series';
  poster?: string;
  addedAt?: number;
  categories?: string[];
  tags?: string[];
  quality?: string;
  hits?: number;
  meta?: Record<string, unknown>;
  streams: StreamSource;
}

const cleanMeta = (m: Record<string, unknown> | undefined) => {
  if (!m) return undefined;
  const str = (v: unknown, n: number) => (typeof v === 'string' && v ? cleanText(v, n) : undefined);
  const https = (v: unknown) => (typeof v === 'string' && v.startsWith('https://') ? v.slice(0, 500) : undefined);
  const list = (v: unknown, n: number) => (Array.isArray(v) ? v.slice(0, n).map((x) => cleanText(x, 60)) : undefined);
  return {
    title: str(m.title, 200),
    poster: https(m.poster),
    backdrop: https(m.backdrop),
    overview: str(m.overview, 600),
    rating: Number(m.rating) || undefined,
    genres: list(m.genres, 5),
    imdbId: typeof m.imdbId === 'string' && /^tt\d+$/.test(m.imdbId) ? m.imdbId : undefined,
    cast: list(m.cast, 5),
    director: list(m.director, 2),
    runtime: str(m.runtime, 20),
  };
};

/** POST /v1/channels  { server: {id,url,name,kind}, channels: {name,logo,category,url}[] }  — live TV for the addon */
const chanSlug = (n: string) =>
  n
    .toLowerCase()
    .replace(/\b(hd|sd|fhd|uhd|4k|live|tv)\b/g, (w) => (w === 'tv' ? 'tv' : ''))
    .replace(/[^a-z0-9\u0980-\u09ff]+/g, '');
async function putChannels(req: Request, env: Env) {
  const ip = clientIp(req);
  if (await limited(env, 'ch:' + (await sha((env.SALT ?? '') + ip)), 60, 3600)) return err(429, 'Too many uploads');
  const text = await req.text();
  if (text.length > 2_000_000) return err(413, 'Too large');
  const body = JSON.parse(text) as { server?: { url?: string; name?: string; kind?: string }; channels?: { name?: unknown; logo?: unknown; category?: unknown; url?: unknown }[] };
  const sv = body.server ?? {};
  const url = typeof sv.url === 'string' ? normalizeUrl(stripSecrets(sv.url)) : '';
  if (!url || !isAllowedServerUrl(url) || (sv.kind !== 'm3u' && sv.kind !== 'livetv')) return err(400, 'Bad server');
  const id = await serverIdFor(url);
  const name = cleanText(sv.name, 80) || new URL(url).hostname;
  await env.DB.prepare('INSERT OR IGNORE INTO servers (id, url, kind, name, status, created_at) VALUES (?, ?, ?, ?, ?, ?)').bind(id, url, sv.kind, name, 'pending', Date.now()).run();
  const now = Date.now();
  const seen = new Set<string>();
  const rows: D1PreparedStatement[] = [];
  for (const c of (Array.isArray(body.channels) ? body.channels : []).slice(0, 800)) {
    const cu = typeof c?.url === 'string' ? c.url : '';
    let ok = false;
    try {
      const u = new URL(cu);
      // panel links with session tokens expire within minutes, so only lasting links are shared
      ok = (u.protocol === 'http:' || u.protocol === 'https:') && !u.username && cu.length < 600 && !(sv.kind === 'livetv' && /token|sess|auth|key|exp|sig/i.test(u.search));
    } catch {
      ok = false;
    }
    const cn = cleanText(c?.name, 80);
    const slug = chanSlug(cn);
    if (!ok || !cn || !slug || seen.has(slug)) continue;
    seen.add(slug);
    const logo = typeof c.logo === 'string' && /^https?:\/\//.test(c.logo) && c.logo.length < 400 ? c.logo : null;
    rows.push(
      env.DB.prepare(
        `INSERT INTO addon_channels (server_id, slug, name, logo, grp, url, updated) VALUES (?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(server_id, slug) DO UPDATE SET name = excluded.name, logo = excluded.logo, grp = excluded.grp, url = excluded.url, updated = excluded.updated
         WHERE addon_channels.url IS NOT excluded.url OR addon_channels.name IS NOT excluded.name OR addon_channels.logo IS NOT excluded.logo
           OR addon_channels.grp IS NOT excluded.grp OR addon_channels.updated < excluded.updated - 86400000`,
      ).bind(id, slug, cn, logo, cleanText(c.category, 40) || null, cu, now),
    );
  }
  rows.push(env.DB.prepare('DELETE FROM addon_channels WHERE server_id = ? AND updated < ?').bind(id, now - 3 * 86400000));
  for (let i = 0; i < rows.length; i += 90) await env.DB.batch(rows.slice(i, i + 90));
  return json({ ok: true, channels: seen.size });
}

/** POST /v1/catalog  { server: {id,url,name,kind}, titles: UpTitle[] }  (≤ 200 titles per call) */
async function putCatalog(req: Request, env: Env) {
  const ip = clientIp(req);
  if (await limited(env, 'cat:' + (await sha((env.SALT ?? '') + ip)), 120, 3600)) return err(429, 'Too many uploads');
  const text = await req.text();
  if (text.length > 4_000_000) return err(413, 'Too large');
  const body = JSON.parse(text) as { server?: { id?: string; url?: string; name?: string; kind?: string }; titles?: UpTitle[] };
  const sv = body.server ?? {};
  const url = typeof sv.url === 'string' ? normalizeUrl(stripSecrets(sv.url)) : '';
  if (!url || !isAllowedServerUrl(url) || !KINDS.has(String(sv.kind))) return err(400, 'Bad server');
  const id = await serverIdFor(url);
  const host = new URL(url).hostname.toLowerCase();
  const name = cleanText(sv.name, 80) || host;
  // the server joins the directory if nobody added it yet (still needs 2 people to be "verified")
  await env.DB.prepare('INSERT OR IGNORE INTO servers (id, url, kind, name, status, created_at) VALUES (?, ?, ?, ?, ?, ?)').bind(id, url, sv.kind, name, 'pending', Date.now()).run();
  // links must point at THIS server (or a private BDIX address) — nothing else gets in
  const okUrl = (u: unknown) => {
    try {
      const x = new URL(String(u));
      return (x.protocol === 'http:' || x.protocol === 'https:') && (x.hostname.toLowerCase() === host || isPrivateIPv4(x.hostname) || (env.DEV_LOOPBACK === '1' && x.hostname === '127.0.0.1'));
    } catch {
      return false;
    }
  };
  // only real videos: a URL with a non-video extension (a site's .js/.ts/.css …) is not a movie
  const VIDEO = /\.(mkv|mp4|m4v|avi|mov|wmv|flv|webm|mpg|mpeg|vob|m2ts|3gp|ts|m3u8)$/i;
  const playable = (f: { url: string; size?: unknown }) => {
    const path = decodeURIComponent(new URL(String(f.url)).pathname);
    if (/node_modules|\/(js|css|assets|vendor|dist)\//i.test(path)) return false;
    const ext = /\.[a-z0-9]{1,5}$/i.exec(path)?.[0];
    if (!ext) return true; // Jellyfin/Emby stream links have no extension
    if (!VIDEO.test(path)) return false;
    return ext.toLowerCase() !== '.ts' || Number(f.size) > 20_000_000;
  };
  const files = (fs: unknown) =>
    (Array.isArray(fs) ? fs : [])
      .filter((f) => f && okUrl(f.url))
      .filter((f) => {
        try {
          return playable(f);
        } catch {
          return false;
        }
      })
      .slice(0, 6)
      .map((f) => ({
        url: String(f.url),
        name: cleanText(f.name, 200),
        size: Number(f.size) || undefined,
        quality: f.quality ? cleanText(f.quality, 10) : undefined,
        format: ['hls', 'file', 'dash', 'web'].includes(f.format) ? f.format : undefined,
        subs: Array.isArray(f.subs) ? f.subs.filter((x: { url: unknown }) => okUrl(x?.url)).slice(0, 4).map((x: { url: string; label: unknown }) => ({ url: String(x.url), label: cleanText(x.label, 30) })) : undefined,
      }));
  const now = Date.now();
  const stmts: D1PreparedStatement[] = [];
  let n = 0;
  for (const t of (body.titles ?? []).slice(0, 200)) {
    const key = cleanText(t.key, 200);
    if (!key || !t.title) continue;
    const st = t.streams ?? ({} as StreamSource);
    const stream: StreamSource = {
      serverName: name,
      files: files(st.files),
      episodes: Array.isArray(st.episodes) ? st.episodes.slice(0, 150).map((e) => ({ season: Number(e.season) || 1, episode: Number(e.episode) || 1, title: cleanText(e.title, 120), files: files(e.files).slice(0, 2) })).filter((e) => e.files.length) : undefined,
    };
    if (!stream.files.length && !stream.episodes?.length) continue;
    const type = t.type === 'series' ? 'series' : 'movie';
    const cats = [...(t.categories ?? []), ...(t.tags ?? [])].slice(0, 14).map((c) => cleanText(c, 30));
    const meta = cleanMeta(t.meta);
    const poster = typeof t.poster === 'string' && /^https?:\/\//.test(t.poster) ? t.poster.slice(0, 500) : null;
    stmts.push(
      env.DB.prepare(
        `INSERT INTO addon_titles (key, type, title, year, poster, meta, cats, quality, added, hits, updated) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(key) DO UPDATE SET title = excluded.title, year = excluded.year, poster = COALESCE(addon_titles.poster, excluded.poster),
           meta = COALESCE(excluded.meta, addon_titles.meta), cats = excluded.cats, quality = excluded.quality,
           added = MAX(COALESCE(addon_titles.added, 0), COALESCE(excluded.added, 0)), hits = MAX(addon_titles.hits, excluded.hits), updated = excluded.updated
         WHERE addon_titles.updated < excluded.updated - 86400000 OR addon_titles.title IS NOT excluded.title OR addon_titles.cats IS NOT excluded.cats
           OR addon_titles.quality IS NOT excluded.quality OR excluded.added > addon_titles.added
           OR (addon_titles.meta IS NULL AND excluded.meta IS NOT NULL) OR (addon_titles.poster IS NULL AND excluded.poster IS NOT NULL)`,
      ).bind(key, type, cleanText(t.title, 200), Number(t.year) || null, poster, meta ? JSON.stringify(meta) : null, '|' + cats.join('|') + '|', t.quality ? cleanText(t.quality, 10) : null, Number(t.addedAt) || (Number(t.year) ? Date.UTC(Number(t.year), 0, 1) : 0), Number(t.hits) || 0, now),
    );
    stmts.push(
      env.DB.prepare(
        `INSERT INTO addon_streams (key, server_id, data, updated) VALUES (?, ?, ?, ?)
         ON CONFLICT(key, server_id) DO UPDATE SET data = excluded.data, updated = excluded.updated
         WHERE addon_streams.data IS NOT excluded.data OR addon_streams.updated < excluded.updated - 86400000`,
      ).bind(key, id, JSON.stringify(stream), now),
    );
    n++;
  }
  if (stmts.length) await env.DB.batch(stmts);
  return json({ ok: true, server: id, count: n });
}

interface TitleRow {
  key: string;
  type: 'movie' | 'series';
  title: string;
  year: number | null;
  poster: string | null;
  meta: string | null;
  cats: string;
  quality: string | null;
  added: number;
  hits: number;
}
const rowToTitle = (r: TitleRow): Title => ({
  key: r.key,
  title: r.title,
  year: r.year ?? undefined,
  type: r.type,
  poster: r.poster ?? undefined,
  posterCandidates: [],
  addedAt: r.added,
  categories: r.cats.split('|').filter(Boolean),
  tags: [],
  quality: r.quality ?? undefined,
  hits: r.hits,
  sources: [],
  meta: r.meta ? JSON.parse(r.meta) : undefined,
});

/**
 * GET /v1/export — every title and live channel in one answer, for scripts/make-catalog.mjs, which
 * turns it into static files (free and unlimited on Cloudflare) that the apps read instead of
 * asking this worker. Two table reads, built at most once per ~55 minutes.
 */
function exportAll(env: Env) {
  return cachedJson(env, 'export', 3300, async () => {
    const [titles, has, ch, srv] = await env.DB.batch([
      env.DB.prepare('SELECT * FROM addon_titles'),
      env.DB.prepare('SELECT DISTINCT key FROM addon_streams'),
      env.DB.prepare(
        `SELECT slug, MAX(name) AS name, MAX(logo) AS logo, MAX(grp) AS grp, COUNT(*) AS n FROM addon_channels GROUP BY slug`,
      ),
      // the community server list: apps download it as a free static file instead of asking this worker
      env.DB.prepare(`SELECT id, url, kind, name, roots, status FROM servers WHERE status != 'blocked' AND reports < 10 ORDER BY created_at DESC LIMIT 3000`),
    ]);
    const playable = new Set((has.results as { key: string }[]).map((r) => r.key));
    const cut = (s: unknown, n: number) => (typeof s === 'string' && s ? (s.length > n ? s.slice(0, n - 1) + '…' : s) : undefined);
    return {
      updated: Date.now(),
      servers: (srv.results as { id: string; url: string; kind: string; name: string; roots: string | null; status: string }[]).map((r) => ({
        id: r.id,
        url: r.url,
        kind: r.kind,
        name: r.name,
        roots: r.roots ? JSON.parse(r.roots) : undefined,
        verified: r.status === 'verified',
      })),
      titles: (titles.results as unknown as TitleRow[])
        .filter((r) => playable.has(r.key))
        .map((r) => {
          const m = toMeta(rowToTitle(r));
          return {
            id: m.id,
            type: m.type,
            name: m.name,
            poster: m.poster,
            background: m.background,
            description: cut(m.description, 320),
            releaseInfo: m.releaseInfo,
            cats: r.cats,
            quality: r.quality ?? undefined,
            added: r.added,
            hits: r.hits,
          };
        }),
      channels: (ch.results as { slug: string; name: string; logo: string | null; grp: string | null; n: number }[]).map((c) => ({
        id: 'janalatv:' + c.slug,
        type: 'tv',
        name: c.name,
        poster: c.logo ?? undefined,
        grp: c.grp ?? undefined,
        n: c.n,
      })),
    };
  }, { 'Cache-Control': 'no-store' });
}

// servers that are known NOT to work from this ISP (tried, never succeeded)
const BLOCKED = `SELECT server_id FROM reach WHERE asn = ?1 AND ok = 0 AND fail > 0`;

/** tt1234567[:s:e] → Janala title key: by stored IMDb id, else by Cinemeta's name + year */
async function imdbToKey(env: Env, id: string, type: string): Promise<{ key: string; season?: number; episode?: number } | null> {
  const m = /^(tt\d+)(?::(\d+):(\d+))?$/.exec(id);
  if (!m) return null;
  const [, tt, s, e] = m;
  const ep = s ? { season: Number(s), episode: Number(e) } : {};
  const hit = await env.DB.prepare("SELECT key FROM addon_titles WHERE type = ?1 AND json_extract(meta, '$.imdbId') = ?2 LIMIT 1").bind(type, tt).first<{ key: string }>();
  if (hit) return { key: hit.key, ...ep };
  try {
    const r = await fetch(`https://v3-cinemeta.strem.io/meta/${type}/${tt}.json`, { cf: { cacheTtl: 86400, cacheEverything: true } } as RequestInit);
    const meta = ((await r.json()) as { meta?: { name?: string; releaseInfo?: string; year?: string } }).meta;
    if (!meta?.name) return null;
    const y = Number(/\d{4}/.exec(meta.releaseInfo ?? meta.year ?? '')?.[0]) || undefined;
    const keys = [titleKey(meta.name, y, type), ...(y ? [titleKey(meta.name, y - 1, type), titleKey(meta.name, y + 1, type)] : []), titleKey(meta.name, undefined, type)];
    const q = await env.DB.prepare(`SELECT key FROM addon_titles WHERE key IN (${keys.map(() => '?').join(',')})`).bind(...keys).all<{ key: string }>();
    const found = keys.find((k) => q.results?.some((x) => x.key === k));
    return found ? { key: found, ...ep } : null;
  } catch {
    return null;
  }
}

const TV_GROUPS = ['Bangla', 'News', 'Sports', 'Hindi', 'Movies', 'Kids', 'Music', 'English', 'Islamic', 'Documentary'];
const TV_MATCH: Record<string, string[]> = {
  Bangla: ['bangla', 'bangladesh', 'bengali', 'bd'],
  News: ['news'],
  Sports: ['sport', 'cricket', 'football'],
  Hindi: ['hindi', 'india'],
  Movies: ['movie', 'cinema', 'film'],
  Kids: ['kid', 'cartoon', 'child'],
  Music: ['music', 'song'],
  English: ['english', 'usa', 'uk', 'international'],
  Islamic: ['islam', 'religio', 'quran'],
  Documentary: ['docu', 'discovery', 'geo', 'nature', 'infotainment'],
};

/** Live TV catalog/meta/stream: channels merged by name across servers; servers known to fail on the viewer's ISP left out */
async function liveTv(env: Env, asn: number, resource: string, id: string, rawExtra: string | undefined, headers: Record<string, string>, origin: string) {
  const ok = `c.server_id NOT IN (${BLOCKED})`;
  const toMeta = (r: { slug: string; name: string; logo: string | null; grp: string | null }) => ({
    id: 'janalatv:' + r.slug,
    type: 'tv',
    name: r.name,
    poster: r.logo ?? `${origin}/v1/tvposter/${encodeURIComponent(r.name)}.svg`,
    logo: r.logo ?? undefined,
    background: `${origin}/v1/tvposter/${encodeURIComponent(r.name)}.svg`,
    posterShape: 'square',
    genres: r.grp ? [r.grp] : undefined,
    description: 'BDIX live TV · জানালা',
  });
  if (resource === 'catalog') {
    const extra = parseExtra(rawExtra);
    const skip = Math.min(Math.max(0, Number(extra.skip) || 0), 3000);
    const where = [ok];
    const args: (string | number)[] = [asn];
    if (extra.search) {
      args.push(`%${extra.search.trim().slice(0, 40)}%`);
      where.push(`c.name LIKE ?${args.length}`);
    }
    if (extra.genre && TV_MATCH[extra.genre]) {
      const ors = TV_MATCH[extra.genre].map((w) => {
        args.push(`%${w}%`);
        return `lower(COALESCE(c.grp,'') || ' ' || c.name) LIKE ?${args.length}`;
      });
      where.push(`(${ors.join(' OR ')})`);
    }
    args.push(skip);
    return cachedJson(env, `tv:${asn}:${rawExtra ?? ''}`, extra.search ? 600 : 900, async () => {
      const rows = await env.DB.prepare(
        `SELECT c.slug, MAX(c.name) AS name, MAX(c.logo) AS logo, MAX(c.grp) AS grp, COUNT(*) AS n FROM addon_channels c WHERE ${where.join(' AND ')}
         GROUP BY c.slug ORDER BY (MAX(c.grp) LIKE '%bangla%' OR MAX(c.grp) LIKE '%bangladesh%') DESC, n DESC, name LIMIT 100 OFFSET ?${args.length}`,
      )
        .bind(...args)
        .all<{ slug: string; name: string; logo: string | null; grp: string | null }>();
      return { metas: (rows.results ?? []).map(toMeta) };
    }, headers);
  }
  const slug = id.startsWith('janalatv:') ? id.slice(9) : '';
  if (!slug) return json(resource === 'meta' ? { meta: null } : { streams: [] });
  const rows = await env.DB.prepare(
    `SELECT c.slug, c.name, c.logo, c.grp, c.url, s.name AS server, COALESCE(r.ok, 0) AS rok FROM addon_channels c
     JOIN servers s ON s.id = c.server_id LEFT JOIN reach r ON r.server_id = c.server_id AND r.asn = ?1
     WHERE c.slug = ?2 AND ${ok} ORDER BY rok DESC, c.updated DESC LIMIT 6`,
  )
    .bind(asn, slug)
    .all<{ slug: string; name: string; logo: string | null; grp: string | null; url: string; server: string }>();
  const list = rows.results ?? [];
  if (!list.length) return json(resource === 'meta' ? { meta: null } : { streams: [] });
  if (resource === 'meta') return json({ meta: toMeta(list[0]) }, 200, headers);
  return json({ streams: list.map((r) => ({ name: 'জানালা\nLIVE', title: `${r.server}\n${r.name}`, url: r.url, behaviorHints: { notWebReady: true } })) }, 200, headers);
}

/** A tidy square tile for channels without a logo: name on a colour picked from the name */
function tvPoster(name: string) {
  const n = name.slice(0, 40);
  let h = 0;
  for (const ch of n) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
  const hue = h % 360;
  const esc = n.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!);
  const words = esc.split(/\s+/);
  const lines: string[] = [];
  for (const w of words) {
    const last = lines[lines.length - 1];
    if (last && (last + ' ' + w).length <= 12) lines[lines.length - 1] = last + ' ' + w;
    else lines.push(w);
  }
  const shown = lines.slice(0, 3);
  const size = shown.some((l) => l.length > 9) ? 40 : 52;
  const y0 = 256 - ((shown.length - 1) * size * 1.15) / 2;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="hsl(${hue},70%,32%)"/><stop offset="1" stop-color="hsl(${(hue + 40) % 360},70%,14%)"/></linearGradient></defs><rect width="512" height="512" rx="64" fill="url(#g)"/><circle cx="440" cy="72" r="14" fill="#e50914"/><text x="402" y="80" font-family="Arial,sans-serif" font-size="22" font-weight="700" fill="#fff" text-anchor="end">LIVE</text>${shown
    .map((l, i) => `<text x="256" y="${y0 + i * size * 1.15}" font-family="Arial,'Noto Sans Bengali',sans-serif" font-size="${size}" font-weight="800" fill="#fff" text-anchor="middle" dominant-baseline="middle">${l}</text>`)
    .join('')}<text x="256" y="470" font-family="Arial,sans-serif" font-size="22" fill="rgba(255,255,255,.6)" text-anchor="middle">জানালা · BDIX</text></svg>`;
  return new Response(svg, { headers: { 'Content-Type': 'image/svg+xml; charset=utf-8', 'Cache-Control': 'public, max-age=604800', 'Access-Control-Allow-Origin': '*' } });
}

/** a file from the static catalog worker (built every 6 h), or null */
async function staticFile(env: Env, path: string): Promise<string | null> {
  if (!env.CATALOG) return null;
  try {
    const r = await env.CATALOG.fetch('https://catalog' + path);
    return r.ok ? await r.text() : null;
  } catch {
    return null;
  }
}

/** the static search index, kept in this isolate for 10 minutes */
let searchIndex: { at: number; list: { id: string; type: string; name: string; poster?: string; releaseInfo?: string }[] } | null = null;
const norm = (x: string) => x.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
async function staticSearch(env: Env, type: string, q: string, skip: number) {
  if (!searchIndex || Date.now() - searchIndex.at > 600_000) {
    const body = await staticFile(env, '/v1/search.json');
    if (body) searchIndex = { at: Date.now(), list: (JSON.parse(body) as { rows: { all: NonNullable<typeof searchIndex>['list'] } }).rows.all };
  }
  if (!searchIndex) return null;
  const words = norm(q).split(' ').filter(Boolean);
  if (!words.length) return { metas: [] };
  const hits = searchIndex.list.filter((t) => t.type === type && words.every((w) => norm(t.name).includes(w)));
  return { metas: hits.slice(skip, skip + 100) };
}

/**
 * Stremio addon. The busy lists (New, Trending, every genre, search) come from the free static
 * catalog, so they cost no database reads and keep working even when the database's daily free
 * limit is used up. Anything that still fails answers with an empty list instead of an error,
 * so Stremio never shows "Failed to fetch".
 */
async function stremioOnline(req: Request, env: Env, path: string) {
  const headers = { 'Cache-Control': 'public, max-age=900' };
  const cm = /^\/catalog\/(movie|series)\/(janala-new|janala-trending)(?:\/([^/]+))?\.json$/.exec(path);
  if (cm) {
    const [, type, id, rawExtra] = cm;
    const extra = parseExtra(rawExtra);
    const skip = Math.max(0, Number(extra.skip) || 0);
    if (extra.search) {
      const r = await staticSearch(env, type, extra.search, skip).catch(() => null);
      if (r) return json(r, 200, headers);
    } else if (skip % 100 === 0 && skip < 1000) {
      const g = extra.genre ? extra.genre.replace(/[^A-Za-z0-9]+/g, '-') : 'all';
      const body = await staticFile(env, `/stremio/${type}/${id}/${g}/${skip}.json`);
      if (body) return new Response(body, { headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS, ...SEC, ...headers } });
    }
  }
  try {
    const r = await stremioDb(req, env, path);
    if (r.status < 400) return r;
  } catch {
    /* database unavailable (daily limit) — answer softly below */
  }
  if (path === '/manifest.json') return json(stremioManifest(), 200, { 'Cache-Control': 'public, max-age=300' });
  if (path.startsWith('/catalog/')) return json({ metas: [] }, 200, { 'Cache-Control': 'public, max-age=120' });
  if (path.startsWith('/meta/')) return json({ meta: null }, 200, { 'Cache-Control': 'public, max-age=120' });
  if (path.startsWith('/stream/')) return json({ streams: [] }, 200, { 'Cache-Control': 'public, max-age=120' });
  return err(404, 'Not found');
}

function stremioManifest() {
  const man0 = manifest({
    id: 'net.janala.bdix',
    version: '1.3.0',
    name: 'জানালা · BDIX',
    description: 'বাংলাদেশের BDIX FTP সার্ভারের নতুন মুভি ও সিরিজ — আপনার ISP-তে যেগুলো চলে। Movies & series from Bangladesh BDIX FTP servers that work on your ISP. Shared by Janala users.',
    logo: 'https://janala.janala-bd.workers.dev/icon.svg',
  });
  // streams also for IMDb ids (tt…): Janala links show up on any movie/series page in Stremio
  return {
    ...man0,
    // proves to stremio-addons.net that this addon's listing belongs to the Janala developer (public, not a secret)
    stremioAddonsConfig: {
      issuer: 'https://stremio-addons.net',
      signature:
        'eyJhbGciOiJkaXIiLCJlbmMiOiJBMTI4Q0JDLUhTMjU2In0..Rsu8zWa90zykSUEahGk6uw.n91YsP92dVWFey3gYIAbR9W3_0htvQoqVcSj--w6_WD_gBlk5HYOWXWikR-NgGt4G0OAR9bU_LnfhTLVPNaqShoVxo6XPeeqbyDLs3YtZZ6B7dztsR-nSr0ZDToOCSHh.4EFkhvchpPb31nS6LrmNKw',
    },
    types: ['movie', 'series', 'tv'],
    idPrefixes: ['janala:', 'janalatv:', 'tt'],
    resources: [
      'catalog',
      { name: 'meta', types: ['movie', 'series', 'tv'], idPrefixes: ['janala:', 'janalatv:'] },
      { name: 'stream', types: ['movie', 'series', 'tv'], idPrefixes: ['janala:', 'janalatv:', 'tt'] },
    ],
    catalogs: [
      { type: 'tv', id: 'janala-tv', name: 'জানালা · লাইভ টিভি', extra: [{ name: 'search', isRequired: false }, { name: 'genre', isRequired: false, options: TV_GROUPS }, { name: 'skip', isRequired: false }] },
      ...man0.catalogs,
    ],
  };
}

async function stremioDb(req: Request, env: Env, path: string) {
  const { asn } = cf(req);
  const man = stremioManifest();
  const headers = { 'Cache-Control': 'private, max-age=300' };
  if (path === '/manifest.json') {
    // the live TV catalog only appears once Janala users have shared some channels
    return cachedJson(
      env,
      'stremio:manifest',
      600,
      async () => {
        const hasTv = await env.DB.prepare('SELECT 1 FROM addon_channels LIMIT 1').first().catch(() => null);
        return hasTv
          ? { ...man, description: 'বাংলাদেশের BDIX সার্ভারের নতুন মুভি, সিরিজ ও লাইভ টিভি — আপনার ISP-তে যেগুলো চলে। Movies, series & live TV from Bangladesh BDIX servers that work on your ISP. Shared by Janala users.' }
          : { ...man, catalogs: man.catalogs.filter((c) => c.type !== 'tv') };
      },
      { 'Cache-Control': 'public, max-age=300' },
    );
  }
  const m = /^\/(catalog|meta|stream)\/(movie|series|tv)\/([^/]+?)(?:\/([^/]+))?\.json$/.exec(path);
  if (!m) return err(404, 'Not found');
  const [, resource, type, rawId, rawExtra] = m;
  const id = decodeURIComponent(rawId);
  if (type === 'tv') return liveTv(env, asn, resource, id, rawExtra, headers, new URL(req.url).origin);

  if (resource === 'catalog') {
    const extra = parseExtra(rawExtra);
    const skip = Math.min(Math.max(0, Number(extra.skip) || 0), 2000);
    const where = ['t.type = ?2', `EXISTS (SELECT 1 FROM addon_streams s WHERE s.key = t.key AND s.server_id NOT IN (${BLOCKED}))`];
    const args: (string | number)[] = [asn, type];
    if (extra.genre) {
      args.push(`%|${extra.genre === '4K' ? '2160p' : extra.genre}|%`);
      where.push(extra.genre === '4K' ? `(t.quality = '2160p' OR t.cats LIKE ?${args.length})` : `t.cats LIKE ?${args.length}`);
    }
    if (extra.search) {
      args.push(`%${extra.search.trim().slice(0, 60)}%`);
      where.push(`t.title LIKE ?${args.length}`);
    }
    const order = id === 'janala-trending' ? 't.hits DESC, t.added DESC' : 't.added DESC';
    args.push(skip);
    return cachedJson(env, `cat:${asn}:${type}:${id}:${rawExtra ?? ''}`, extra.search ? 900 : 1800, async () => {
      const rows = await env.DB.prepare(`SELECT t.* FROM addon_titles t WHERE ${where.join(' AND ')} ORDER BY ${order} LIMIT 100 OFFSET ?${args.length}`)
        .bind(...args)
        .all<TitleRow>();
      return { metas: (rows.results ?? []).map((r) => toMeta(rowToTitle(r))) };
    }, headers);
  }

  const p = /^tt\d+/.test(id) && resource === 'stream' ? await imdbToKey(env, id, type) : parseId(id);
  if (!p) return json(resource === 'meta' ? { meta: null } : { streams: [] });
  const row = await env.DB.prepare('SELECT * FROM addon_titles WHERE key = ?').bind(p.key).first<TitleRow>();
  if (!row) return json(resource === 'meta' ? { meta: null } : { streams: [] });
  // links from servers that work on this ISP first, unknown ones after, known-bad ones left out
  const srows = await env.DB.prepare(
    `SELECT s.data, COALESCE(r.ok, 0) AS ok FROM addon_streams s LEFT JOIN reach r ON r.server_id = s.server_id AND r.asn = ?2
     WHERE s.key = ?1 AND s.server_id NOT IN (${BLOCKED.replace('?1', '?2')}) ORDER BY ok DESC, s.updated DESC LIMIT 8`,
  )
    .bind(p.key, asn)
    .all<{ data: string }>();
  const sources: StreamSource[] = (srows.results ?? []).map((x) => JSON.parse(x.data));
  const t = rowToTitle(row);

  if (resource === 'meta') {
    const meta = toMeta(t);
    if (t.type === 'series') {
      const seen = new Map<string, { season: number; episode: number; title: string }>();
      for (const s of sources) for (const e of s.episodes ?? []) if (!seen.has(`${e.season}:${e.episode}`)) seen.set(`${e.season}:${e.episode}`, e);
      const released = new Date(t.addedAt || Date.now()).toISOString();
      meta.videos = [...seen.values()]
        .sort((a, b) => a.season - b.season || a.episode - b.episode)
        .map((e) => ({ id: `${stremioId(t.key)}:${e.season}:${e.episode}`, title: e.title && e.title !== t.title && !/^S\d+\s*E\d+$/i.test(e.title) ? e.title : `Episode ${e.episode}`, season: e.season, episode: e.episode, released }));
      // a "series" whose server lists plain files (no episode numbers): one playable entry
      if (!meta.videos.length && sources.some((s) => s.files.length)) meta.videos = [{ id: `${stremioId(t.key)}:1:1`, title: t.title, season: 1, episode: 1, released }];
    }
    return json({ meta }, 200, headers);
  }
  return json({ streams: toStreams(sources, p.season, p.episode) }, 200, headers);
}

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
    netPolicy.allowLoopback = env.DEV_LOOPBACK === '1'; // local testing only
    const url = new URL(req.url);
    const p = url.pathname.replace(/\/+$/, '') || '/';
    // Stremio first: its lists come from the free static catalog and must keep answering even
    // when the database is unavailable (daily free limit used up)
    if (p.startsWith('/stremio/')) {
      await ensureSchema(env).catch(() => {});
      return await stremioOnline(req, env, url.pathname.slice(8)).catch(() => json({}, 200));
    }
    // copies of Janala built from the source code get no answers from this server (when enforced):
    // they can run their own directory — see the README
    if (APP_ONLY.test(p) && env.KEY_MODE === 'enforce' && !official(req, env))
      return json({ error: 'This server answers official Janala apps only. Run your own Janala directory: https://github.com/shamim0183/janala' }, 403);
    try {
      await ensureSchema(env);
      if (p === '/' ) return json({ name: 'Janala directory', docs: 'https://github.com/shamim0183/janala' });
      if (p === '/v1/whoami' && req.method === 'GET') return json(cf(req), 200, { 'Cache-Control': 'private, max-age=600' });
      if (p === '/v1/dl' && req.method === 'POST') return await countDownload(req, env);
      if (p === '/v1/servers' && req.method === 'GET') return await listServers(env);
      if (p === '/v1/servers' && req.method === 'POST') return await addServer(req, env);
      if (p === '/v1/reach' && req.method === 'POST') return await reportReach(req, env);
      if (p === '/v1/report' && req.method === 'POST') return await report(req, env);
      if (p === '/v1/meta' && req.method === 'GET') return await meta(req, env);
      if (p === '/v1/trending' && req.method === 'GET') return await trending(env);
      if (p === '/v1/export' && req.method === 'GET') {
        if (limitedMem('export:' + clientIp(req), 10, 3600)) return err(429, 'Slow down');
        return await exportAll(env);
      }
      if (p === '/v1/pair' && req.method === 'POST') return await newPair(req, env);
      if (p === '/v1/catalog' && req.method === 'POST') return await putCatalog(req, env);
      if (p === '/v1/channels' && req.method === 'POST') return await putChannels(req, env);
      if (p.startsWith('/v1/tvposter/')) return tvPoster(decodeURIComponent(p.slice(13).replace(/\.svg$/, '')));
      const pm = p.match(/^\/(v1\/)?pair\/(\d{6})$/);
      if (pm && pm[1] && req.method === 'GET') return await getPair(env, pm[2]);
      if (pm && !pm[1] && req.method === 'GET') return pairPage(pm[2]);
      if (pm && !pm[1] && req.method === 'POST') return await setPair(req, env, pm[2]);
      if (p === '/v1/reviews' && req.method === 'GET') return await listReviews(env);
      if (p === '/v1/reviews' && req.method === 'POST') return await addReview(req, env);
      if (p === '/v1/hello' && req.method === 'POST') return await hello(req, env);
      if (p === '/v1/posts' && req.method === 'GET') return await listPosts(req, env);
      if (p === '/v1/posts/ev' && req.method === 'POST') return await postEvent(req, env);
      const pi = p.match(/^\/v1\/posts\/img\/(\d+)$/);
      if (pi && req.method === 'GET') return await postImage(env, Number(pi[1]));
      if (p.startsWith('/v1/admin/')) return await admin(req, env, p);
      return err(404, 'Not found');
    } catch (e) {
      return err(400, e instanceof Error ? e.message : 'Bad request');
    }
  },
  async scheduled(_e: ScheduledEvent, env: Env) {
    await ensureSchema(env);
    const now = Date.now();
    await env.DB.batch([
      env.DB.prepare('DELETE FROM rate WHERE reset < ?').bind(Math.floor(now / 1000)),
      env.DB.prepare('DELETE FROM pairs WHERE created < ?').bind(now - 3600_000),
      env.DB.prepare('DELETE FROM active WHERE day < ?').bind(new Date(now - 90 * 86400_000).toISOString().slice(0, 10)),
      env.DB.prepare('DELETE FROM resp_cache WHERE expires < ?').bind(now - 2 * 86400_000),
      // the last two days' device counts, recounted from the device rows (a missed +1 while the
      // database was over its daily limit, or a deploy mid-day, can't leave a wrong number)
      env.DB.prepare('INSERT OR REPLACE INTO daily_active (day, n) SELECT day, COUNT(*) FROM active WHERE day >= ? GROUP BY day').bind(
        new Date(now + 6 * 3600_000 - 86400_000).toISOString().slice(0, 10),
      ),
    ]);
  },
};
