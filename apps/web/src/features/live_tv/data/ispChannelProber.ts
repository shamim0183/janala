/**
 * Data layer for Live TV: cached parallel HTTP 200 ISP stream probing and
 * exclusive channel assignment across simultaneous live matches.
 */
import type { Channel } from '@janala/core';
import type { FootballMatch } from '../../../lib/directory';
import { freshChannelUrl } from '../../../lib/engine';
import { assignExclusiveChannels, pickMatchCandidates } from '../domain/broadcasterRules';

const probeCache = new Map<string, { ok: boolean; at: number }>();
const PROBE_TTL = 5 * 60_000;

export async function probeChannelActive(c: Channel): Promise<boolean> {
  const hit = probeCache.get(c.id);
  if (hit && Date.now() - hit.at < PROBE_TTL) return hit.ok;
  const ctrl = new AbortController();
  const timer = window.setTimeout(() => ctrl.abort(), 3000);
  try {
    const url = await freshChannelUrl(c, 60_000);
    const res = await fetch(url, { method: 'GET', signal: ctrl.signal });
    const ok = res.status === 200;
    try {
      res.body?.cancel();
    } catch { /* ignore */ }
    probeCache.set(c.id, { ok, at: Date.now() });
    return ok;
  } catch {
    probeCache.set(c.id, { ok: false, at: Date.now() });
    return false;
  } finally {
    clearTimeout(timer);
  }
}

/** what was found while the line was down doesn't count */
export const forgetProbes = (l: Channel[]) => l.forEach((c) => probeCache.delete(c.id));

export async function resolveExclusiveActiveChannels(
  liveMatches: FootballMatch[],
  channels: Channel[],
): Promise<Record<string, Channel | null>> {
  const candsByMatch = new Map<string, Channel[]>();
  const unique = new Map<string, Channel>();
  for (const m of liveMatches) {
    const cands = pickMatchCandidates(m, channels, 8);
    candsByMatch.set(m.id, cands);
    for (const c of cands) unique.set(c.id, c);
  }
  const toProbe = [...unique.values()];
  const activeIds = new Set<string>();
  for (let i = 0; i < toProbe.length; i += 6) {
    const batch = toProbe.slice(i, i + 6);
    const res = await Promise.all(batch.map(probeChannelActive));
    res.forEach((ok, j) => {
      if (ok) activeIds.add(batch[j].id);
    });
  }
  const activeByMatch = new Map<string, Channel[]>();
  for (const m of liveMatches) {
    activeByMatch.set(
      m.id,
      (candsByMatch.get(m.id) ?? []).filter((c) => activeIds.has(c.id)),
    );
  }
  return assignExclusiveChannels(liveMatches, activeByMatch);
}
