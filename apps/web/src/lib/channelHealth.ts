/**
 * Which live TV channels really play on THIS internet (ISP) — same idea as Janala Next.
 *
 * The channel list is every live server's playlist together (6000+), but most streams only answer
 * inside one ISP or are dead. The device checks them quietly in the background and remembers the
 * result per network (ASN), so Live TV shows only what works here.
 *  • hosts first: all channels of one host share a fate → a dead / other-ISP host is ruled out with 2 checks
 *  • then each channel on the hosts that answer (a small GET of its .m3u8, or a HEAD for other streams)
 *  • results last 14 days (works) / 7 days (doesn't); only expired or new ones are re-checked
 *  • a channel that fails to play is checked once more and hidden if it really doesn't answer
 *  • waits while something plays: the picture gets the whole device and the whole line
 *  • fail-open: if nothing passes at all (a broken check), nothing is hidden
 */
import { useSyncExternalStore } from 'react';
import { stableUrl, type Channel } from '@janala/core';
import { db } from './db';

const OK_TTL = 14 * 864e5;
const BAD_TTL = 7 * 864e5;

type Rec = [ok: 0 | 1, at: number];
let asn = 0;
let m: Record<string, Rec> = {};
let fullPass = false;
let running = false;
let dirty = false;
let saveT: ReturnType<typeof setTimeout> | null = null;
let version = 0;
let progress: [number, number] | null = null;
const subs = new Set<() => void>();
const emit = () => {
  version++;
  subs.forEach((f) => f());
};

// ── a video or channel is playing: no new checks until it stops ──
const players = new Set<unknown>();
let resume: (() => void)[] = [];
/** returns the release; call it when the playing stops */
export function holdHealth(): () => void {
  const me = {};
  players.add(me);
  subs.forEach((f) => f());
  return () => {
    if (!players.delete(me) || players.size) return;
    const go = resume;
    resume = [];
    go.forEach((f) => f());
    subs.forEach((f) => f());
  };
}
const whenIdle = () => (players.size ? new Promise<void>((r) => resume.push(r)) : Promise.resolve());
/** React: true while the check waits for the player */
export function useHealthWaiting(): boolean {
  return useSyncExternalStore(
    (f) => (subs.add(f), () => subs.delete(f)),
    () => players.size > 0,
  );
}

const SHOW_ALL = 'janala:live-show-all';
export function liveShowAll(): boolean {
  try {
    return localStorage.getItem(SHOW_ALL) === '1';
  } catch {
    return false;
  }
}
export function setLiveShowAll(v: boolean) {
  try {
    localStorage.setItem(SHOW_ALL, v ? '1' : '0');
  } catch {
    /* private mode */
  }
  emit();
}

/** stable short key for one copy of a channel (its playlist URL) */
function keyOf(c: Channel): string {
  const u = stableUrl(c.url);
  let h = 0x811c9dc5;
  for (let i = 0; i < u.length; i++) {
    h ^= u.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h.toString(36);
}
const fresh = (v: Rec) => Date.now() - v[1] < (v[0] ? OK_TTL : BAD_TTL);

export async function loadHealth(forAsn: number) {
  if (forAsn === asn && version > 0) return;
  await flush();
  asn = forAsn;
  m = {};
  fullPass = false;
  try {
    const j = await db.get<{ m: Record<string, Rec>; full: boolean }>('chhealth:' + forAsn);
    if (j?.m) m = j.m;
    fullPass = !!j?.full;
  } catch {
    /* nothing saved */
  }
  emit();
}

/** true = plays here · false = doesn't · undefined = not checked (an old "works" still counts) */
function state(c: Channel): boolean | undefined {
  const v = m[keyOf(c)];
  if (!v) return undefined;
  if (!fresh(v)) return v[0] ? true : undefined;
  return v[0] === 1;
}

function mark(c: Channel, ok: boolean) {
  m[keyOf(c)] = [ok ? 1 : 0, Date.now()];
  dirty = true;
  if (!saveT) saveT = setTimeout(() => ((saveT = null), void flush()), 4000);
}

async function flush() {
  if (!dirty || !asn) return;
  dirty = false;
  const cut = Date.now() - 21 * 864e5;
  for (const k of Object.keys(m)) if (m[k][1] < cut) delete m[k];
  await db.set('chhealth:' + asn, { m, full: fullPass });
}

/** the channels to show: working copies first, then (before the first full check) unchecked ones */
export function healthyChannels(all: Channel[]): Channel[] {
  const anyOk = Object.values(m).some((v) => v[0] === 1);
  if (liveShowAll() || !anyOk) return all;
  const ok: Channel[] = [];
  const unknown: Channel[] = [];
  for (const c of all) {
    const st = state(c);
    if (st === true) ok.push(c);
    else if (st === undefined && !fullPass) unknown.push(c);
  }
  return unknown.length ? [...ok, ...unknown] : ok;
}

/** React: re-render when results change */
export function useHealthVersion(): number {
  return useSyncExternalStore(
    (f) => (subs.add(f), () => subs.delete(f)),
    () => version,
  );
}
/** React: [checked, total] while a check runs, else null */
export function useHealthProgress(): [number, number] | null {
  return useSyncExternalStore(
    (f) => (subs.add(f), () => subs.delete(f)),
    () => progress,
  );
}

function hostOf(c: Channel): string {
  try {
    return new URL(c.url).host;
  } catch {
    return c.url;
  }
}

async function pool<T>(items: T[], n: number, work: (x: T) => Promise<void>) {
  let i = 0;
  const worker = async () => {
    while (i < items.length) {
      const x = items[i++];
      try {
        await work(x);
      } catch {
        /* one bad channel never stops the rest */
      }
    }
  };
  await Promise.all(Array.from({ length: Math.max(1, Math.min(16, n)) }, worker));
}

/** check every copy without a fresh result; probe = can this copy be played here */
export async function runHealth(copies: Channel[], probe: (c: Channel) => Promise<boolean>, workers: number) {
  if (running || !copies.length || !asn) return;
  const asnAtStart = asn;
  const todo = copies.filter((c) => {
    const v = m[keyOf(c)];
    return !v || !fresh(v);
  });
  if (!todo.length) {
    if (!fullPass) {
      fullPass = true;
      dirty = true;
      await flush();
      emit();
    }
    return;
  }
  running = true;
  const check = async (c: Channel) => {
    await whenIdle();
    if (asn !== asnAtStart) throw new Error('network changed');
    return probe(c);
  };
  let done = 0;
  let sinceUi = 0;
  const total = todo.length;
  const tick = (n: number) => {
    done += n;
    sinceUi += n;
    progress = [done, total];
    if (sinceUi >= 40) {
      sinceUi = 0;
      emit();
    } else subs.forEach((f) => f());
  };
  progress = [0, total];
  emit();
  try {
    const byHost = new Map<string, Channel[]>();
    for (const c of todo) {
      const h = hostOf(c);
      const l = byHost.get(h);
      if (l) l.push(c);
      else byHost.set(h, [c]);
    }
    const hosts = [...byHost.values()].sort((a, b) => b.length - a.length);
    const perChannel: Channel[] = [];
    await pool(hosts, workers, async (list) => {
      if (asn !== asnAtStart) return;
      const samples = list.slice(0, 2);
      let alive = false;
      for (const s of samples) {
        const ok = await check(s);
        mark(s, ok);
        tick(1);
        if (ok) {
          alive = true;
          break;
        }
      }
      const rest = list.filter((c) => !samples.includes(c) || (alive && !m[keyOf(c)]));
      if (!alive) {
        for (const c of rest) mark(c, false);
        tick(rest.length);
      } else perChannel.push(...rest);
    });
    await pool(perChannel, workers, async (c) => {
      if (asn !== asnAtStart) return;
      const v = m[keyOf(c)];
      if (!(v && fresh(v))) mark(c, await check(c));
      tick(1);
    });
    if (asn === asnAtStart) fullPass = true;
    dirty = true;
    await flush();
  } finally {
    running = false;
    progress = null;
    emit();
  }
}

/** the player could not play it: check once more, hide it here if it really doesn't answer */
export async function channelFailed(copies: Channel[], probe: (c: Channel) => Promise<boolean>) {
  for (const c of copies) if (!(await probe(c))) mark(c, false);
  emit();
}
