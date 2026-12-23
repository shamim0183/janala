/**
 * Which live TV channels really play on THIS internet (ISP) — same idea as Janala Next.
 *
 * The channel list is every live server's playlist together (6000+), but most streams only answer
 * inside one ISP or are dead. The device checks them quietly in the background and remembers the
 * result per network (ASN), so Live TV shows only what works here.
 *  • hosts first: all channels of one host share a fate → a dead / other-ISP host is ruled out with 2 checks
 *  • then each channel on the hosts that answer (a small GET of its .m3u8, or a HEAD for other streams)
 *  • results last 14 days (works) / 7 days (doesn't) / 1 day (no answer at all); only expired or new ones are re-checked
 *  • a channel that fails to play is checked once more and hidden if it really doesn't answer
 *  • waits while something plays: the picture gets the whole device and the whole line
 *  • how fast each one answered is kept too: Live TV shows the quick ones first
 *  • fail-open: if nothing passes at all (a broken check), nothing is hidden
 */
import { useSyncExternalStore } from 'react';
import { stableUrl, type Channel } from '@janala/core';
import { db } from './db';

const OK_TTL = 14 * 864e5;
const BAD_TTL = 7 * 864e5;
/** no answer at all can be a short outage of that server or this line: asked again the next day */
const SILENT_TTL = 864e5;

/** [works, when checked, how many ms the answer took (not in results saved before 22 Dec 2026)] */
type Rec = [ok: 0 | 1, at: number, ms?: number];
/** 2: a playlist must really list video. Older "works" results still count, but are checked again. */
const RULES = 2;
/** a check: the answer time in ms · 'no' = the server answers but this channel doesn't play · 'silent' = no answer at all */
export type Probed = number | 'no' | 'silent';
export type Probe = (c: Channel) => Promise<Probed>;
let asn = 0;
let m: Record<string, Rec> = {};
let fullPass = false;
let running = false;
let dirty = false;
let saveT: ReturnType<typeof setTimeout> | null = null;
let version = 0;
let runs = 0;
let lastEmit = 0;
let progress: [number, number] | null = null;
const subs = new Set<() => void>();
const emit = () => {
  lastEmit = Date.now();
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

const FULL_FIRST = 'janala:live-full';
/** phone: a channel opens straight in full screen, without the small player */
export function liveFullFirst(): boolean {
  try {
    return localStorage.getItem(FULL_FIRST) === '1';
  } catch {
    return false;
  }
}
export function setLiveFullFirst(v: boolean) {
  try {
    localStorage.setItem(FULL_FIRST, v ? '1' : '0');
  } catch {
    /* private mode */
  }
  emit();
}

/** stable short key for one copy of a channel (its playlist URL) */
const keys = new WeakMap<Channel, string>(); // asked for thousands of channels on every step of the check
function keyOf(c: Channel): string {
  const known = keys.get(c);
  if (known) return known;
  const u = stableUrl(c.url);
  let h = 0x811c9dc5;
  for (let i = 0; i < u.length; i++) {
    h ^= u.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  const k = h.toString(36);
  keys.set(c, k);
  return k;
}
const fresh = (v: Rec) => Date.now() - v[1] < (v[0] ? OK_TTL : BAD_TTL);

export async function loadHealth(forAsn: number) {
  if (forAsn === asn && version > 0) return;
  await flush();
  asn = forAsn;
  m = {};
  fullPass = false;
  try {
    const j = await db.get<{ m: Record<string, Rec>; full: boolean; rules?: number }>('chhealth:' + forAsn);
    if (j?.m) m = j.m;
    fullPass = !!j?.full;
    if (j?.rules !== RULES) for (const v of Object.values(m)) if (v[0]) v[1] = Math.min(v[1], Date.now() - OK_TTL);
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

function mark(c: Channel, r: Probed) {
  m[keyOf(c)] = typeof r === 'string' ? [0, r === 'silent' ? Date.now() - BAD_TTL + SILENT_TTL : Date.now()] : [1, Date.now(), Math.round(r)];
  dirty = true;
  if (!saveT) saveT = setTimeout(() => ((saveT = null), void flush()), 4000);
}

async function flush() {
  if (!dirty || !asn) return;
  dirty = false;
  const cut = Date.now() - 21 * 864e5;
  for (const k of Object.keys(m)) if (m[k][1] < cut) delete m[k];
  await db.set('chhealth:' + asn, { m, full: fullPass, rules: RULES });
}

/** checked, and it plays on this internet */
export const playsHere = (c: Channel) => state(c) === true;
/** how quickly it answered here: 0 fast · 1 normal (or not measured) · 2 slow. Steps, not exact times: those change every minute. */
export function speedHere(c: Channel): 0 | 1 | 2 {
  const ms = m[keyOf(c)]?.[2];
  return ms === undefined ? 1 : ms < 400 ? 0 : ms < 1200 ? 1 : 2;
}
/** a picture came: it plays here, whatever the check said */
export function channelPlayed(c: Channel) {
  if (!asn || playsHere(c)) return;
  mark(c, 800); // the time wasn't measured: "normal"
  emit();
}

/** the channels to show: working copies first, then (before the first full check) unchecked ones, then the ones the viewer
 *  keeps (♥) although a check got no answer: a favourite never disappears by itself */
export function healthyChannels(all: Channel[], kept: (c: Channel) => boolean = () => false): Channel[] {
  const anyOk = Object.values(m).some((v) => v[0] === 1);
  if (liveShowAll() || !anyOk) return all;
  const ok: Channel[] = [];
  const unknown: Channel[] = [];
  const rest: Channel[] = [];
  for (const c of all) {
    const st = state(c);
    if (st === true) ok.push(c);
    else if (st === undefined && !fullPass) unknown.push(c);
    else if (kept(c)) rest.push(c);
  }
  return unknown.length || rest.length ? [...ok, ...unknown, ...rest] : ok;
}

/** React: re-render when results change */
export function useHealthVersion(): number {
  return useSyncExternalStore(
    (f) => (subs.add(f), () => subs.delete(f)),
    () => version,
  );
}
/** React: how many checks have finished (a good moment to put the list in order) */
export function useHealthRuns(): number {
  return useSyncExternalStore(
    (f) => (subs.add(f), () => subs.delete(f)),
    () => runs,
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

/** check every copy without a fresh result; probe = can this copy be played here, and how fast does it answer */
export async function runHealth(copies: Channel[], probe: Probe, workers: number) {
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
  const total = todo.length;
  const tick = (n: number) => {
    done += n;
    progress = [done, total];
    // the list and its counts move on every second and a half: often enough to watch, rarely enough to stay smooth
    if (Date.now() - lastEmit >= 1500) emit();
    else subs.forEach((f) => f());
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
      // a silent host is out after 2; one that answers gets up to 8, spread over its list (a few channels are always off air)
      const step = Math.max(1, Math.floor(list.length / 8));
      const spread = list.length > 8 ? Array.from({ length: 8 }, (_, i) => list[i * step]) : list;
      const samples: Channel[] = [];
      let alive = false;
      let silent = 0;
      for (const s of spread) {
        const r = await check(s);
        samples.push(s);
        mark(s, r);
        tick(1);
        if (r === 'silent' && ++silent === 2) break;
        if (typeof r === 'number') {
          alive = true;
          break;
        }
      }
      const rest = list.filter((c) => !samples.includes(c) || (alive && !m[keyOf(c)]));
      if (!alive) {
        for (const c of rest) mark(c, 'silent');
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
    runs++;
    progress = null;
    emit();
  }
}

/** the player could not play it: check once more, hide it here if it really doesn't answer */
export async function channelFailed(copies: Channel[], probe: Probe) {
  for (const c of copies) {
    const r = await probe(c);
    if (typeof r === 'string') mark(c, r);
  }
  emit();
}
