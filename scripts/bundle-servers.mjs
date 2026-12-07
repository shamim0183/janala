// CI, before the web build: put the current community server list into the app
// (apps/web/src/lib/bundled-servers.json), so a fresh install finds servers even when
// Cloudflare can't answer. Static catalog first, the directory second; on failure the
// committed copy stays.
import { readFileSync, writeFileSync } from 'node:fs';

const out = new URL('../apps/web/src/lib/bundled-servers.json', import.meta.url);
const pick = (r) => ({ id: r.id, url: r.url, kind: r.kind, name: r.name, roots: r.roots });
let rows = [];
for (const [url, key] of [
  ['https://janala-catalog.janala-bd.workers.dev/v1/servers.json', 'rows'],
  ['https://janala-directory.janala-bd.workers.dev/v1/servers', 'servers'],
]) {
  try {
    const r = await fetch(url, { signal: AbortSignal.timeout(20000), headers: { 'X-Janala-Key': process.env.JANALA_APP_KEY ?? '' } });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    rows = ((await r.json())[key] ?? []).map(pick);
    if (rows.length) break;
  } catch (e) {
    console.log('could not read', url, String(e));
  }
}
if (rows.length) {
  writeFileSync(out, JSON.stringify({ rows }));
  console.log(`bundled ${rows.length} servers`);
} else console.log('kept the committed list:', JSON.parse(readFileSync(out, 'utf8')).rows.length, 'servers');
