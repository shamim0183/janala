/**
 * Builds Janala's static catalog (catalog/public) from the directory's /v1/export.
 * Static files on Cloudflare are free and unlimited, so apps read these instead of asking
 * the directory worker for every row (the free plan allows 100k worker requests a day).
 *
 *   /v1/home.json    trending + new movies and series, live TV
 *   /v1/movie.json   one row per genre      /v1/series.json  same for series
 *   /v1/tv.json      every live channel (apps filter groups themselves)
 *   /v1/search.json  small index of every title (apps search it themselves)
 *
 * usage: node scripts/make-catalog.mjs [--from export.json] [--dir https://…workers.dev]
 * Exits with an error (nothing written) if the export looks broken, so a bad run never
 * replaces the last good catalog.
 */
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const out = join(root, 'catalog/public');
const arg = (n) => {
  const i = process.argv.indexOf(n);
  return i > 0 ? process.argv[i + 1] : undefined;
};
const DIR = arg('--dir') ?? 'https://janala-directory.janala-bd.workers.dev';

async function fetchExport(url) {
  let lastErr;
  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      const r = await fetch(url, { headers: { 'X-Janala-Key': process.env.JANALA_APP_KEY ?? '' } });
      if (r.ok) return await r.json();
      lastErr = new Error(`export failed: HTTP ${r.status} ${(await r.text()).slice(0, 300)}`);
    } catch (e) {
      lastErr = e;
    }
    if (attempt < 3) await new Promise((res) => setTimeout(res, attempt * 5000));
  }
  throw lastErr;
}

let data;
if (arg('--from')) data = JSON.parse(readFileSync(arg('--from'), 'utf8'));
else data = await fetchExport(`${DIR}/v1/export`);
const titles = Array.isArray(data.titles) ? data.titles : [];
const channels = Array.isArray(data.channels) ? data.channels : [];
if (!titles.length) throw new Error('export has no titles — keeping the last catalog');

// same lists as the directory's Stremio catalogs (packages/core/src/stremio.ts GENRES)
const GENRES = ['Bangla', 'Hindi', 'English', 'South Indian', 'Dual Audio', 'Korean', 'Animation', 'Anime', 'Action', 'Thriller', 'Comedy', 'Horror', 'Documentary', 'Foreign', '4K'];
const ROW = 40;

const meta = (t) => ({ id: t.id, type: t.type, name: t.name, poster: t.poster, background: t.background, description: t.description, releaseInfo: t.releaseInfo });
const byNew = (a, b) => (b.added ?? 0) - (a.added ?? 0);
const byHot = (a, b) => (b.hits ?? 0) - (a.hits ?? 0) || byNew(a, b);
const of = (type) => titles.filter((t) => t.type === type);
const top = (list, sort, n = ROW) => [...list].sort(sort).slice(0, n).map(meta);
const inGenre = (t, g) => (g === '4K' ? t.quality === '2160p' || (t.cats ?? '').includes('|2160p|') : (t.cats ?? '').includes(`|${g}|`));
const hot = (list) => {
  const h = list.filter((t) => (t.hits ?? 0) > 0);
  return h.length >= 10 ? top(h, byHot) : top(list, byHot);
};

const bangla = (c) => /bangla|bangladesh/i.test(c.grp ?? '');
const tv = [...channels].sort((a, b) => Number(bangla(b)) - Number(bangla(a)) || (b.n ?? 0) - (a.n ?? 0) || String(a.name).localeCompare(String(b.name)));
const tvMeta = (c) => ({ id: c.id, type: 'tv', name: c.name, poster: c.poster, group: c.grp });

const updated = data.updated ?? Date.now();
const files = {
  'home.json': {
    'movie-trending': hot(of('movie')),
    'movie-new': top(of('movie'), byNew),
    'series-trending': hot(of('series')),
    'series-new': top(of('series'), byNew),
    tv: tv.slice(0, ROW).map(tvMeta),
  },
  'movie.json': Object.fromEntries(GENRES.map((g) => [g, top(of('movie').filter((t) => inGenre(t, g)), byNew, 30)])),
  'series.json': Object.fromEntries(GENRES.map((g) => [g, top(of('series').filter((t) => inGenre(t, g)), byNew, 30)])),
  'tv.json': { all: tv.map(tvMeta) },
  // community servers: apps keep their own copy and only download this now and then
  'servers.json': Array.isArray(data.servers) ? data.servers : [],
  'search.json': { all: [...titles].sort(byHot).map((t) => ({ id: t.id, type: t.type, name: t.name, poster: t.poster, releaseInfo: t.releaseInfo })) },
};

rmSync(out, { recursive: true, force: true });
mkdirSync(join(out, 'v1'), { recursive: true });
for (const [name, rows] of Object.entries(files)) writeFileSync(join(out, 'v1', name), JSON.stringify({ updated, rows }));
// Stremio catalogs as plain files: the directory worker hands these out for the New / Trending
// lists (and each genre), so Stremio never needs a database read for them.
//   /stremio/<type>/<janala-new|janala-trending>/<genre-slug|all>/<skip>.json
const slug = (g) => (g ? g.replace(/[^A-Za-z0-9]+/g, '-') : 'all');
const PAGE = 100;
const PAGES = 10;
let stremioFiles = 0;
for (const type of ['movie', 'series']) {
  const list = of(type);
  const lists = {
    'janala-new': { '': [...list].sort(byNew), ...Object.fromEntries(GENRES.map((g) => [g, list.filter((t) => inGenre(t, g)).sort(byNew)])) },
    'janala-trending': { '': [...list].sort(byHot) },
  };
  for (const [id, byGenre] of Object.entries(lists))
    for (const [g, sorted] of Object.entries(byGenre)) {
      const dir = join(out, 'stremio', type, id, slug(g));
      mkdirSync(dir, { recursive: true });
      for (let p = 0; p < PAGES; p++) {
        const metas = sorted.slice(p * PAGE, (p + 1) * PAGE).map(meta);
        if (p > 0 && !metas.length) break;
        writeFileSync(join(dir, `${p * PAGE}.json`), JSON.stringify({ metas }));
        stremioFiles++;
      }
    }
}

writeFileSync(join(out, 'index.html'), '<!doctype html><meta charset="utf-8"><title>Janala catalog</title><p>Janala static catalog. See <a href="https://github.com/shamim0183/janala">github.com/shamim0183/janala</a>.');
writeFileSync(
  join(out, '_headers'),
  '/v1/*\n  Access-Control-Allow-Origin: *\n  Cache-Control: public, max-age=600\n/stremio/*\n  Access-Control-Allow-Origin: *\n  Cache-Control: public, max-age=900\n',
);
console.log(`catalog: ${titles.length} titles, ${channels.length} channels, ${stremioFiles} stremio pages`);
