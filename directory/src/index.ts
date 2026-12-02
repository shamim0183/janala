/**
 * Janala community directory — a tiny, free Cloudflare Worker + D1 database.
 *
 * It only stores PUBLIC server addresses (never sessions/passwords) plus anonymous
 * "works on ISP X" statistics. The cloud can't reach BDIX servers itself, so every
 * app reports what it can reach, and a server becomes "verified" once two different
 * people have confirmed it. This is how a server added in Khulna shows up automatically
 * for a user in Dhaka whose ISP also peers with it.
 */
import { isAllowedServerUrl, isPrivateIPv4, normalizeUrl, serverIdFor, stripSecrets } from '../../packages/core/src/net';
import { handleStremio, manifest } from '../../packages/core/src/stremio';
import type { Title } from '../../packages/core/src/catalog';
import type { StreamSource } from '../../packages/core/src/stremio';

interface Env {
  DB: D1Database;
  TMDB_KEY?: string;
  ADMIN_TOKEN?: string;
  SALT?: string;
  /** local testing only: accept 127.0.0.1 links */
  DEV_LOOPBACK?: string;
}

const KINDS = new Set(['h5ai', 'autoindex', 'emby', 'jellyfin', 'livetv', 'm3u', 'cms', 'flixhub', 'softin', 'portal']);
const MAX_BODY = 32 * 1024;

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type',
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
  const c = (req as unknown as { cf?: { asn?: number; asOrganization?: string; country?: string; city?: string } }).cf ?? {};
  return { asn: Number(c.asn ?? 0), isp: String(c.asOrganization ?? 'Unknown ISP').slice(0, 80), country: c.country, city: c.city };
}

/** Fixed-window rate limit stored in D1. */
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
  `CREATE TABLE IF NOT EXISTS servers ( id          TEXT PRIMARY KEY, url         TEXT NOT NULL UNIQUE, kind        TEXT NOT NULL, name        TEXT NOT NULL, roots       TEXT, status      TEXT NOT NULL DEFAULT 'pending', created_at  INTEGER NOT NULL, verified_at INTEGER, submitter   TEXT, reports     INTEGER NOT NULL DEFAULT 0 )`,
  `CREATE INDEX IF NOT EXISTS servers_status ON servers(status)`,
  `CREATE TABLE IF NOT EXISTS reach ( server_id TEXT NOT NULL, asn       INTEGER NOT NULL, isp       TEXT, ok        INTEGER NOT NULL DEFAULT 0, fail      INTEGER NOT NULL DEFAULT 0, last_ok   INTEGER, PRIMARY KEY (server_id, asn) )`,
  `CREATE TABLE IF NOT EXISTS witness ( server_id TEXT NOT NULL, ip_hash   TEXT NOT NULL, PRIMARY KEY (server_id, ip_hash) )`,
  `CREATE TABLE IF NOT EXISTS rate ( key   TEXT PRIMARY KEY, count INTEGER NOT NULL, reset INTEGER NOT NULL )`,
  `CREATE TABLE IF NOT EXISTS pairs ( code    TEXT PRIMARY KEY, url     TEXT, created INTEGER NOT NULL )`,
  `CREATE TABLE IF NOT EXISTS shelves ( asn INTEGER PRIMARY KEY, isp TEXT, data TEXT NOT NULL, count INTEGER NOT NULL, updated INTEGER NOT NULL )`,
];
let schemaReady: Promise<unknown> | null = null;
function ensureSchema(env: Env) {
  schemaReady ??= env.DB.batch(SCHEMA.map((q) => env.DB.prepare(q))).catch((e) => {
    schemaReady = null;
    throw e;
  });
  return schemaReady;
}

// ── handlers ─────────────────────────────────────────────────────────────────

async function listServers(env: Env) {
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
  return json({ servers, updatedAt: Date.now() }, 200, { 'Cache-Control': 'public, max-age=300' });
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
  if (await limited(env, 'meta:' + clientIp(req), 3000, 3600)) return err(429, 'Slow down');
  const params: Record<string, string> = { query: q, include_adult: 'false' };
  if (/^\d{4}$/.test(y)) params[t === 'tv' ? 'first_air_date_year' : 'year'] = y;
  let data = await tmdb(env, `search/${t}`, params);
  if (!data.results?.length && params.year) {
    delete params.year;
    data = await tmdb(env, `search/${t}`, params);
  }
  const r = data.results?.[0];
  return json(r ? shapeMeta(r, t) : null, 200, { 'Cache-Control': 'public, max-age=604800' });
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
async function admin(req: Request, env: Env, path: string) {
  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  if (!env.ADMIN_TOKEN || env.ADMIN_TOKEN.length < 24 || !timingSafeEqual(token, env.ADMIN_TOKEN)) return err(401, 'Unauthorized');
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
  return err(404, 'Not found');
}

// ── Online Stremio addon: one "shelf" per ISP (ASN), uploaded by Janala PC apps on that ISP ──
interface ShelfTitle extends Omit<Title, 'sources' | 'posterCandidates'> {
  streams: StreamSource[];
}
const SHELF_MAX = 1_800_000;

/** keep only playable links on BDIX servers people actually added (no random internet links) */
function cleanStreams(list: unknown, hosts: Set<string>, loopback = false): StreamSource[] {
  if (!Array.isArray(list)) return [];
  const okUrl = (u: unknown) => {
    try {
      const x = new URL(String(u));
      return (x.protocol === 'http:' || x.protocol === 'https:') && (isPrivateIPv4(x.hostname) || hosts.has(x.hostname.toLowerCase()) || (loopback && x.hostname === '127.0.0.1'));
    } catch {
      return false;
    }
  };
  const files = (fs: unknown) =>
    (Array.isArray(fs) ? fs : [])
      .filter((f) => f && okUrl(f.url))
      .slice(0, 8)
      .map((f) => ({ url: String(f.url), name: cleanText(f.name, 200), size: Number(f.size) || undefined, quality: f.quality ? cleanText(f.quality, 10) : undefined, format: ['hls', 'file', 'dash', 'web'].includes(f.format) ? f.format : undefined, subs: Array.isArray(f.subs) ? f.subs.filter((x: { url: unknown }) => okUrl(x?.url)).slice(0, 4).map((x: { url: string; label: unknown }) => ({ url: String(x.url), label: cleanText(x.label, 30) })) : undefined }));
  return list.slice(0, 4).map((s) => ({
    serverName: cleanText(s?.serverName, 60),
    files: files(s?.files),
    episodes: Array.isArray(s?.episodes) ? s.episodes.slice(0, 120).map((e: { season: unknown; episode: unknown; title: unknown; files: unknown }) => ({ season: Number(e.season) || 1, episode: Number(e.episode) || 1, title: cleanText(e.title, 120), files: files(e.files) })) : undefined,
  }));
}

async function putShelf(req: Request, env: Env) {
  const who = cf(req);
  if (!who.asn) return err(400, 'Unknown network');
  if (await limited(env, 'shelf:' + who.asn + ':' + (await sha((env.SALT ?? '') + clientIp(req))), 6, 3600)) return err(429, 'Too many uploads');
  const text = await req.text();
  if (text.length > 6_000_000) return err(413, 'Too large');
  const body = JSON.parse(text) as { titles?: ShelfTitle[] };
  const rows = await env.DB.prepare('SELECT url FROM servers').all<{ url: string }>();
  const hosts = new Set((rows.results ?? []).map((r) => { try { return new URL(r.url).hostname.toLowerCase(); } catch { return ''; } }));
  const titles: ShelfTitle[] = [];
  for (const t of (body.titles ?? []).slice(0, 1200)) {
    const streams = cleanStreams(t.streams, hosts, env.DEV_LOOPBACK === '1');
    if (!streams.some((s) => s.files.length || s.episodes?.some((e) => e.files.length))) continue;
    titles.push({
      key: cleanText(t.key, 200),
      title: cleanText(t.title, 200),
      year: Number(t.year) || undefined,
      type: t.type === 'series' ? 'series' : 'movie',
      poster: typeof t.poster === 'string' && /^https?:\/\//.test(t.poster) ? t.poster.slice(0, 500) : undefined,
      addedAt: Number(t.addedAt) || undefined,
      categories: (Array.isArray(t.categories) ? t.categories : []).slice(0, 8).map((c) => cleanText(c, 30)),
      tags: (Array.isArray(t.tags) ? t.tags : []).slice(0, 8).map((c) => cleanText(c, 30)),
      quality: t.quality ? cleanText(t.quality, 10) : undefined,
      hits: Number(t.hits) || 0,
      meta: t.meta
        ? {
            title: t.meta.title ? cleanText(t.meta.title, 200) : undefined,
            poster: typeof t.meta.poster === 'string' && t.meta.poster.startsWith('https://') ? t.meta.poster.slice(0, 500) : undefined,
            backdrop: typeof t.meta.backdrop === 'string' && t.meta.backdrop.startsWith('https://') ? t.meta.backdrop.slice(0, 500) : undefined,
            overview: t.meta.overview ? cleanText(t.meta.overview, 600) : undefined,
            rating: Number(t.meta.rating) || undefined,
            genres: Array.isArray(t.meta.genres) ? t.meta.genres.slice(0, 5).map((g) => cleanText(g, 30)) : undefined,
            imdbId: typeof t.meta.imdbId === 'string' && /^tt\d+$/.test(t.meta.imdbId) ? t.meta.imdbId : undefined,
            cast: Array.isArray(t.meta.cast) ? t.meta.cast.slice(0, 5).map((g) => cleanText(g, 60)) : undefined,
            director: Array.isArray(t.meta.director) ? t.meta.director.slice(0, 2).map((g) => cleanText(g, 60)) : undefined,
            runtime: t.meta.runtime ? cleanText(t.meta.runtime, 20) : undefined,
          }
        : undefined,
      streams,
    });
  }
  if (!titles.length) return err(400, 'Nothing playable');
  let data = JSON.stringify(titles);
  while (data.length > SHELF_MAX && titles.length > 50) {
    titles.splice(Math.floor(titles.length * 0.85));
    data = JSON.stringify(titles);
  }
  // don't let a tiny upload wipe a big shelf another PC on the same ISP made recently
  const prev = await env.DB.prepare('SELECT count, updated FROM shelves WHERE asn = ?').bind(who.asn).first<{ count: number; updated: number }>();
  if (prev && titles.length < prev.count * 0.4 && Date.now() - prev.updated < 3 * 86400_000) return json({ ok: true, kept: prev.count });
  await env.DB.prepare('INSERT OR REPLACE INTO shelves (asn, isp, data, count, updated) VALUES (?, ?, ?, ?, ?)').bind(who.asn, who.isp, data, titles.length, Date.now()).run();
  shelfCache.delete(who.asn);
  return json({ ok: true, count: titles.length, isp: who.isp });
}

const shelfCache = new Map<number, { at: number; titles: Title[]; streams: Map<string, StreamSource[]>; isp: string }>();
async function shelfFor(env: Env, asn: number) {
  const c = shelfCache.get(asn);
  if (c && Date.now() - c.at < 120_000) return c;
  const row = await env.DB.prepare('SELECT isp, data FROM shelves WHERE asn = ?').bind(asn).first<{ isp: string; data: string }>();
  const list: ShelfTitle[] = row ? JSON.parse(row.data) : [];
  const streams = new Map<string, StreamSource[]>();
  const titles: Title[] = list.map((t) => {
    streams.set(t.key, t.streams);
    const { streams: _s, ...rest } = t;
    void _s;
    return { ...rest, posterCandidates: [], sources: [], tags: rest.tags ?? [], categories: rest.categories ?? [], hits: rest.hits ?? 0 } as Title;
  });
  const v = { at: Date.now(), titles, streams, isp: row?.isp ?? '' };
  shelfCache.set(asn, v);
  return v;
}

async function stremioOnline(req: Request, env: Env, path: string) {
  const who = cf(req);
  const shelf = await shelfFor(env, who.asn);
  const man = manifest({
    id: 'net.janala.bdix',
    version: '1.0.0',
    name: 'জানালা · BDIX',
    description: `আপনার ISP${shelf.isp ? ` (${shelf.isp})` : ''}-র BDIX FTP সার্ভারের নতুন মুভি ও সিরিজ — জানালা কমিউনিটি থেকে। Newest movies & series from the BDIX FTP servers on your ISP, shared by Janala users.`,
    logo: 'https://janala.janala-bd.workers.dev/icon.svg',
  });
  const out = await handleStremio(path, { catalog: () => shelf.titles, resolve: async (t) => shelf.streams.get(t.key) ?? [] }, man);
  // per-ISP answers: never let a shared cache give one ISP another's shelf
  return json(out.body, out.status, { 'Cache-Control': `private, max-age=${Math.min(out.cache ?? 0, 600)}`, 'Access-Control-Allow-Origin': '*' });
}

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
    const url = new URL(req.url);
    const p = url.pathname.replace(/\/+$/, '') || '/';
    try {
      await ensureSchema(env);
      if (p === '/' ) return json({ name: 'Janala directory', docs: 'https://github.com/shamim0183/janala' });
      if (p === '/v1/whoami' && req.method === 'GET') return json(cf(req), 200, { 'Cache-Control': 'private, max-age=600' });
      if (p === '/v1/servers' && req.method === 'GET') return await listServers(env);
      if (p === '/v1/servers' && req.method === 'POST') return await addServer(req, env);
      if (p === '/v1/reach' && req.method === 'POST') return await reportReach(req, env);
      if (p === '/v1/report' && req.method === 'POST') return await report(req, env);
      if (p === '/v1/meta' && req.method === 'GET') return await meta(req, env);
      if (p === '/v1/trending' && req.method === 'GET') return await trending(env);
      if (p === '/v1/pair' && req.method === 'POST') return await newPair(req, env);
      if (p === '/v1/shelf' && req.method === 'POST') return await putShelf(req, env);
      if (p.startsWith('/stremio/')) return await stremioOnline(req, env, url.pathname.slice(8));
      const pm = p.match(/^\/(v1\/)?pair\/(\d{6})$/);
      if (pm && pm[1] && req.method === 'GET') return await getPair(env, pm[2]);
      if (pm && !pm[1] && req.method === 'GET') return pairPage(pm[2]);
      if (pm && !pm[1] && req.method === 'POST') return await setPair(req, env, pm[2]);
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
    ]);
  },
};
