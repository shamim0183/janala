/**
 * Device sync, part 2: settings and Live TV favourites (same rules as Janala Next: lib/engine/sync_extras.dart).
 *  - SYNC keys follow the newest change on any linked device.
 *  - COPY keys (Home layout, subtitle look) are only filled in once, on a newly linked device that still has the
 *    default; later changes never touch another device.
 *  - Never sent: servers / playlists the viewer added (their links can hold passwords), external player choice.
 * Changes are found by comparing with what was last synced, so the settings screens need no extra code.
 * Pure functions (no storage here), so they can be tested.
 */
export type SetVal = string | number | string[];
export type SetVals = Record<string, SetVal>;
export type SetMeta = Record<string, { v: SetVal; u: number }>;
export type LiveMeta = Record<string, { u: number; del?: 1 }>;
export type LiveItem = { k: string; u: number; del?: 1 };

/** every key with its default; the server keeps the same list */
export const SET_DEFAULTS: SetVals = {
  lang: 'en', // app language
  aud: [], audx: [], sub: [], subx: [], // audio / subtitle language order and blocked languages
  subl: 'auto', // Normal's single subtitle choice
  fsrv: [], // favourite servers (ids)
  hhide: [], horder: [], hpin: [], lhide: [], // Home rows hidden / order / pinned, Live TV categories hidden
  ssize: 100, scol: 0, slift: 0, // subtitle size %, colour index, height %
};
export const COPY_KEYS = ['hhide', 'horder', 'hpin', 'lhide', 'ssize', 'scol', 'slift'];
export const COPY_WINDOW_MS = 86400_000;
const LIVE_MAX = 200;
const TOMBSTONE_MS = 90 * 86400_000;

const same = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);
const has = (o: object, k: string) => Object.prototype.hasOwnProperty.call(o, k);

/** a value from outside, or null when it isn't the kind this key holds */
export function cleanSetVal(k: string, v: unknown): SetVal | null {
  if (!has(SET_DEFAULTS, k)) return null;
  const d = SET_DEFAULTS[k];
  if (Array.isArray(d)) return Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string' && !!x).slice(0, 100) : null;
  if (typeof d === 'number') return typeof v === 'number' && isFinite(v) ? Math.round(v) : null;
  if (typeof v !== 'string' || !v) return null;
  return k === 'lang' && v !== 'bn' && v !== 'en' ? null : v;
}

/**
 * Notes what changed since the last sync. The first time (meta = null) nothing has a real time yet: a choice made
 * before linking counts as 1 and an untouched default as 0, so linking a fresh TV never resets a set-up phone.
 * [justLinked] false = linked before this version: its app language stays as it is until somebody changes it.
 */
export function touchSet(cur: SetVals, meta: SetMeta | null, now: number, justLinked: boolean): { meta: SetMeta; changed: boolean } {
  const out: SetMeta = { ...(meta || {}) };
  let changed = false;
  for (const k of Object.keys(cur)) {
    const m = out[k];
    if (!m) {
      const u = same(cur[k], SET_DEFAULTS[k]) && !(k === 'lang' && !justLinked) ? 0 : 1;
      out[k] = { v: cur[k], u };
      if (u) changed = true;
    } else if (!same(m.v, cur[k])) {
      out[k] = { v: cur[k], u: Math.max(now, m.u + 1) };
      changed = true;
    }
  }
  return { meta: out, changed };
}

export function exportSet(meta: SetMeta): SetMeta {
  const out: SetMeta = {};
  for (const k of Object.keys(meta)) if (meta[k].u > 0) out[k] = meta[k];
  return out;
}

/** what to change on this device; [copy] = this device was just linked, the one-time copy is still open */
export function planSet(remote: unknown, cur: SetVals, meta: SetMeta, copy: boolean): SetMeta {
  const out: SetMeta = {};
  if (!remote || typeof remote !== 'object') return out;
  for (const k of Object.keys(cur)) {
    const r = (remote as Record<string, { v?: unknown; u?: unknown } | undefined>)[k];
    if (!r || typeof r !== 'object') continue;
    const v = cleanSetVal(k, r.v);
    const u = Number(r.u) || 0;
    if (v === null || u <= 0) continue;
    if (COPY_KEYS.indexOf(k) >= 0) {
      if (copy && same(cur[k], SET_DEFAULTS[k]) && !same(v, cur[k])) out[k] = { v, u };
    } else if (u > (meta[k]?.u ?? 0)) out[k] = { v, u };
  }
  return out;
}

/** only plain channel names travel: other keys hold a server / playlist id and mean nothing elsewhere */
export const syncableLive = (k: string) => k.length <= 80 && /^[a-z0-9\u0980-\u09ff]+$/.test(k);

export function touchLive(favs: string[], meta: LiveMeta | null, now: number): { meta: LiveMeta; changed: boolean } {
  const out: LiveMeta = {};
  let changed = false;
  for (const k of Object.keys(meta || {})) {
    const m = (meta as LiveMeta)[k];
    if (!m.del || now - m.u < TOMBSTONE_MS) out[k] = m;
  }
  const cur = favs.filter(syncableLive);
  cur.forEach((k, i) => {
    if (out[k] && !out[k].del) return;
    // hearts from before linking get a small number: they join the list, but never undo a later removal
    out[k] = { u: meta ? Math.max(now - i, (out[k]?.u || 0) + 1) : Math.max(1, 1000 - i) };
    changed = true;
  });
  const on = new Set(cur);
  for (const k of Object.keys(out)) {
    if (out[k].del || on.has(k)) continue;
    out[k] = { u: Math.max(now, out[k].u + 1), del: 1 };
    changed = true;
  }
  return { meta: out, changed };
}

export function exportLive(meta: LiveMeta): LiveItem[] {
  return Object.keys(meta)
    .map((k): LiveItem => (meta[k].del ? { k, u: meta[k].u, del: 1 } : { k, u: meta[k].u }))
    .sort((a, b) => b.u - a.u)
    .slice(0, LIVE_MAX);
}

/** the new favourites after the other devices' changes; null = nothing to do */
export function applyLive(remote: unknown, favs: string[], meta: LiveMeta): { favs: string[]; meta: LiveMeta } | null {
  if (!Array.isArray(remote)) return null;
  const m: LiveMeta = { ...meta };
  let list = favs;
  let dirty = false;
  const add: LiveItem[] = [];
  for (const it of remote as (Partial<LiveItem> | null)[]) {
    if (!it || typeof it.k !== 'string' || !syncableLive(it.k)) continue;
    const u = Number(it.u) || 0;
    if (u <= (m[it.k]?.u ?? 0)) continue;
    m[it.k] = it.del ? { u, del: 1 } : { u };
    dirty = true;
    const k = it.k;
    if (it.del) list = list.filter((x) => x !== k);
    else if (list.indexOf(k) < 0) add.push({ k, u });
  }
  if (!dirty) return null;
  return { favs: [...add.sort((a, b) => b.u - a.u).map((x) => x.k), ...list], meta: m };
}

type Prog = { p: number; d: number; u: number; l?: string; w?: 1 };
/** the newest [max] entries that fit: the server refuses a whole sync that is too big */
export function newestProg(prog: Record<string, Prog>, max: number, room: number): Record<string, Prog> {
  const out: Record<string, Prog> = {};
  let used = 2;
  for (const [k, v] of Object.entries(prog).sort((a, b) => b[1].u - a[1].u).slice(0, max)) {
    used += JSON.stringify(k).length + JSON.stringify(v).length + 2;
    if (used > room) break;
    out[k] = v;
  }
  return out;
}
