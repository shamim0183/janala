/**
 * Shares this ISP's newest titles (with playable links) to the online Janala Stremio addon,
 * so anyone on the same ISP can add one link to Stremio. Runs a few minutes after start and
 * every 6 hours. Only public server addresses/links are sent — never sessions or passwords.
 * Turn off with the app's "share servers" setting.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { freshness, type HttpClient, type StreamSource, type Title } from '../../../packages/core/src/index';
import { loadLibrary, resolveForAddon } from './library';

const DIRECTORY = process.env.JANALA_DIRECTORY_URL || 'https://janala-directory.janala-bd.workers.dev';
const KEEP = 3 * 86400_000;

interface CacheEntry {
  at: number;
  streams: StreamSource[];
}

function pick(catalog: Title[]): Title[] {
  const fresh = (type: string, n: number) => catalog.filter((t) => t.type === type && !t.tags.includes('CAM')).sort((a, b) => freshness(b) - freshness(a)).slice(0, n);
  const hot = [...catalog].filter((t) => t.hits > 0).sort((a, b) => b.hits - a.hits).slice(0, 100);
  const seen = new Set<string>();
  return [...fresh('movie', 450), ...fresh('series', 220), ...hot].filter((t) => !seen.has(t.key) && (seen.add(t.key), true));
}

/** trim to what Stremio needs: a few files per title, one source's episode list */
function slim(list: StreamSource[]): StreamSource[] {
  return list.slice(0, 3).map((s, i) => ({
    serverName: s.serverName,
    files: s.files.filter((f) => f.format !== 'web').slice(0, 4),
    episodes: i === 0 ? s.episodes?.slice(0, 120).map((e) => ({ ...e, files: e.files.slice(0, 2) })) : undefined,
  }));
}

let busy = false;
export async function shareShelf(libDir: string, http: HttpClient, log: (s: string) => void) {
  if (busy) return;
  try {
    const prefs = JSON.parse(readFileSync(join(libDir, 'prefs.json'), 'utf8')) as { shareServers?: boolean };
    if (prefs.shareServers === false) return;
  } catch {
    /* no prefs yet → default on, like the app */
  }
  busy = true;
  try {
    const lib = loadLibrary(libDir);
    if (!lib.catalog.length) return;
    const cacheFile = join(libDir, 'shelf-cache.json');
    let cache: Record<string, CacheEntry> = {};
    try {
      cache = JSON.parse(readFileSync(cacheFile, 'utf8'));
    } catch {
      /* first run */
    }
    const titles = pick(lib.catalog);
    let i = 0;
    await Promise.all(
      Array.from({ length: 4 }, async () => {
        while (i < titles.length) {
          const t = titles[i++];
          const c = cache[t.key];
          if (c && Date.now() - c.at < KEEP) continue;
          const streams = slim(await resolveForAddon(lib, t, http));
          cache[t.key] = { at: Date.now(), streams };
        }
      }),
    );
    const keep = new Set(titles.map((t) => t.key));
    for (const k of Object.keys(cache)) if (!keep.has(k)) delete cache[k];
    writeFileSync(cacheFile, JSON.stringify(cache));

    const body = titles
      .filter((t) => cache[t.key]?.streams.some((s) => s.files.length || s.episodes?.length))
      .map((t) => ({
        key: t.key,
        title: t.title,
        year: t.year,
        type: t.type,
        poster: t.poster?.startsWith('http') ? t.poster : undefined,
        addedAt: t.addedAt,
        categories: t.categories,
        tags: t.tags,
        quality: t.quality,
        hits: t.hits,
        meta: t.meta,
        streams: cache[t.key].streams,
      }));
    const r = await fetch(`${DIRECTORY}/v1/shelf`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ titles: body }), signal: AbortSignal.timeout(60000) });
    const res = (await r.json().catch(() => ({}))) as { count?: number; isp?: string; error?: string };
    log(r.ok ? `Shared ${res.count ?? body.length} titles with Janala Stremio users on ${res.isp ?? 'your ISP'}` : `Stremio share skipped: ${res.error ?? r.status}`);
  } catch {
    /* offline — next time */
  } finally {
    busy = false;
  }
}
