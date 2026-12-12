useStore.setState({ catalog, rows });
  queueMeta(rows.flatMap((r) => r.items.slice(0, LITE ? 10 : 18)));
}

function scheduleRebuild(ms = 800) {
  if (rebuildTimer) return;
  rebuildTimer = setTimeout(() => {
    rebuildTimer = null;
    if (LITE && Date.now() - lastInputAt < 5000) {
      scheduleRebuild(3000);
      return;
    }
    rebuild();
  }, ms);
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
          scheduleRebuild(LITE ? 12000 : 1500);
        }
      })
      .finally(() => {
        metaRunning--;
        if (!metaQueue.length)
          db.set(
            'metas',
            [...metas].filter(([, v]) => v),
          );
        pumpMeta();
      });
  }
}
export function ensureMeta(tt: Title) {
