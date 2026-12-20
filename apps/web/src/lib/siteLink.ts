// The website link shown in the app (Share Janala, "download from …" hints).
// janalabd.cv is the nice name, but a domain can lapse; the workers.dev address is Cloudflare's own and
// never does. So: ask workers.dev which link to use, check that link really answers as Janala, and fall
// back to workers.dev if it doesn't. The answer is remembered, so sharing works offline too.
export const SITE_PREFERRED = 'https://janalabd.cv';
export const SITE_FALLBACK = 'https://janala.janala-bd.workers.dev';
const KEY = 'janala:siteLink';
const RECHECK_MS = 12 * 3600_000;

let cur = SITE_PREFERRED;
try {
  const saved = JSON.parse(localStorage.getItem(KEY) || 'null') as { url?: string; at?: number } | null;
  if (saved?.url) cur = saved.url;
} catch {
  /* private mode */
}

/** e.g. https://janalabd.cv */
export const siteLink = (): string => cur;
/** e.g. janalabd.cv — for text */
export const siteHost = (): string => cur.replace(/^https?:\/\//, '');

async function getJson(url: string): Promise<Record<string, unknown> | null> {
  const ac = new AbortController();
  const timer = setTimeout(() => ac.abort(), 6000);
  try {
    const r = await fetch(`${url}/site.json?t=${Date.now()}`, { cache: 'no-store', signal: ac.signal });
    if (!r.ok) return null;
    const j = (await r.json()) as unknown;
    return j && typeof j === 'object' ? (j as Record<string, unknown>) : null;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/** Re-check (at most twice a day). Offline or both unreachable → keep the remembered link. */
export async function refreshSiteLink(force = false): Promise<void> {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY) || 'null') as { at?: number } | null;
    if (!force && saved?.at && Date.now() - saved.at < RECHECK_MS) return;
  } catch {
    /* ignore */
  }
  const cfg = await getJson(SITE_FALLBACK);
  if (!cfg || cfg.app !== 'janala') return; // can't reach Cloudflare right now: decide later
  const want = typeof cfg.share === 'string' && /^https:\/\//.test(cfg.share) ? cfg.share.replace(/\/+$/, '') : SITE_PREFERRED;
  let ok = want === SITE_FALLBACK;
  if (!ok) ok = (await getJson(want))?.app === 'janala'; // a lapsed or parked domain won't answer like this
  cur = ok ? want : SITE_FALLBACK;
  try {
    localStorage.setItem(KEY, JSON.stringify({ url: cur, at: Date.now() }));
  } catch {
    /* private mode */
  }
}
