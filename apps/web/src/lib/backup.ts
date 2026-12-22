/**
 * Backup file (#148): history, lists and settings in one small JSON file the viewer keeps, for when every linked
 * device is gone. The same file works in Janala Next (lib/engine/backup.dart, same rules).
 * In it: only what is listed here. Never: sync / supporter keys, device ids, theme, servers or playlists added by hand
 * (their links can hold passwords).
 * A file from outside is not trusted: [cleanBackup] keeps only known fields of the right kind and size.
 */
import { cleanSetVal, SET_DEFAULTS, syncableLive, type SetVals } from './syncExtras';

export const BACKUP_MAX_BYTES = 5 * 1024 * 1024;
const MAX_PROG = 20_000;
const MAX_LIST = 5000;
const MAX_LIVE = 1000;

type Item = { k: string; u: number; del?: 1 };
export interface Backup {
  app: 'janala';
  kind: 'backup';
  v: 1;
  at: number;
  prog: Record<string, { p: number; d: number; u: number; l?: string; w?: 1 }>;
  continue: Item[];
  later: Item[];
  fav: Item[];
  ep: Record<string, { v: string; u: number }>;
  live: Item[];
  set: SetVals;
  more: { speed?: number; hideCam?: boolean };
}

const isObj = (v: unknown): v is Record<string, unknown> => !!v && typeof v === 'object' && !Array.isArray(v);
const int = (v: unknown, max: number) => (typeof v === 'number' && isFinite(v) ? Math.min(max, Math.max(0, Math.floor(v))) : 0);
/** a title key as Janala makes them; names that would touch an object's own machinery, and links, are left out */
const okKey = (k: unknown): k is string => typeof k === 'string' && k.length > 0 && k.length <= 300 && k !== '__proto__' && !/:\/\//.test(k) && !k.startsWith('file|');

function items(v: unknown, now: number, max: number, ok: (k: unknown) => k is string = okKey): Item[] {
  if (!Array.isArray(v)) return [];
  const out: Item[] = [];
  for (const it of v) {
    if (out.length >= max) break;
    // a time in the future would win over everything the viewer does later
    if (isObj(it) && ok(it.k)) out.push(it.del === 1 ? { k: it.k, u: int(it.u, now), del: 1 } : { k: it.k, u: int(it.u, now) });
  }
  return out;
}

/** the parts of a backup that are safe to use, or null when it isn't a Janala backup */
export function cleanBackup(raw: unknown, now: number): Backup | null {
  if (!isObj(raw) || raw.app !== 'janala' || raw.kind !== 'backup' || raw.v !== 1) return null;
  const prog: Backup['prog'] = {};
  let n = 0;
  for (const [k, v] of Object.entries(isObj(raw.prog) ? raw.prog : {})) {
    if (!okKey(k) || !isObj(v)) continue;
    if (++n > MAX_PROG) break;
    prog[k] = { p: int(v.p, 1e6), d: int(v.d, 1e6), u: int(v.u, now) };
    if (typeof v.l === 'string' && v.l) prog[k].l = v.l.slice(0, 32);
    if (v.w === 1) prog[k].w = 1;
  }
  const ep: Backup['ep'] = {};
  n = 0;
  for (const [k, v] of Object.entries(isObj(raw.ep) ? raw.ep : {})) {
    if (!okKey(k) || !isObj(v) || typeof v.v !== 'string' || !/^\d{1,4}:\d{1,5}$/.test(v.v)) continue;
    if (++n > MAX_LIST) break;
    ep[k] = { v: v.v, u: int(v.u, now) };
  }
  const set: SetVals = {};
  for (const k of Object.keys(SET_DEFAULTS)) {
    const v = isObj(raw.set) ? cleanSetVal(k, raw.set[k]) : null;
    if (v !== null && JSON.stringify(v).length <= 20_000) set[k] = v;
  }
  const m = isObj(raw.more) ? raw.more : {};
  const more: Backup['more'] = {};
  if (typeof m.speed === 'number' && m.speed >= 0.5 && m.speed <= 2) more.speed = m.speed;
  if (typeof m.hideCam === 'boolean') more.hideCam = m.hideCam;
  return {
    app: 'janala',
    kind: 'backup',
    v: 1,
    at: int(raw.at, now),
    prog,
    continue: items(raw.continue, now, MAX_LIST),
    later: items(raw.later, now, MAX_LIST),
    fav: items(raw.fav, now, MAX_LIST),
    ep,
    live: items(raw.live, now, MAX_LIVE, (k): k is string => typeof k === 'string' && syncableLive(k)),
    set,
    more,
  };
}

/**
 * Restoring is the viewer's own wish, so what is in the file comes back even when it was removed here after the
 * backup was made (in a sync the later removal wins). `mine` is a backup of this device as it is now.
 * What is here already, and anything watched since, stays as it is. Same rules as Next (reviveBackup in backup.dart).
 */
export function reviveBackup(b: Backup, mine: Backup, now: number): Backup {
  const back = (name: 'later' | 'fav' | 'live') => {
    const have = new Set(mine[name].filter((x) => !x.del).map((x) => x.k));
    return b[name]
      .filter((x) => !x.del && !have.has(x.k))
      .sort((x, y) => y.u - x.u)
      .map((x, i) => ({ k: x.k, u: now - i })); // same order as before
  };
  const titleOf = (k: string) => k.split('|')[0];
  const newest = (x: Backup) => {
    const out = new Map<string, number>();
    for (const [k, v] of Object.entries(x.prog)) out.set(titleOf(k), Math.max(v.u, out.get(titleOf(k)) ?? 0));
    return out;
  };
  // "Continue watching": a title taken off here comes back, unless it was watched here after the backup
  const removed = new Map(mine.continue.filter((x) => x.del).map((x) => [x.k, x.u] as const));
  const file = newest(b);
  const here = newest(mine);
  const shift = new Map<string, number>();
  const cont = b.continue.map((x) => {
    if (x.del || (removed.get(x.k) ?? -1) < x.u || (here.get(x.k) ?? 0) > (file.get(x.k) ?? 0)) return x;
    shift.set(x.k, now - (file.get(x.k) ?? now));
    return { k: x.k, u: now };
  });
  const prog: Backup['prog'] = {};
  for (const [k, v] of Object.entries(b.prog)) prog[k] = { ...v, u: v.u + (shift.get(titleOf(k)) ?? 0) };
  return { ...b, later: back('later'), fav: back('fav'), live: back('live'), continue: cont, prog };
}

/** what is in it, for the question before restoring */
export const backupCounts = (b: Backup) => ({
  history: Object.keys(b.prog).length,
  lists: [...b.later, ...b.fav].filter((x) => !x.del).length,
  live: b.live.filter((x) => !x.del).length,
});

export const backupName = (at: number) => {
  const d = new Date(at);
  const two = (n: number) => String(n).padStart(2, '0');
  return `janala-backup-${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}.json`;
};
