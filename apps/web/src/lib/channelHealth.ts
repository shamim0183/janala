/**
 * Which live TV channels really play on THIS internet (ISP) — same idea as Janala Next.
 *
 * The channel list is every live server's playlist together (6000+), but most streams only answer
 * inside one ISP or are dead. The device checks them quietly in the background and remembers the
 * result per network (ASN), so Live TV shows only what works here.
 *  • hosts first, many at once: all channels of one host share a fate → a dead / other-ISP host is ruled out with 2 checks
 *    (asked together: each waits for seconds before it counts as silent)
 *  • then each channel on the hosts that answer (a small GET of its .m3u8, or a HEAD for other streams), a few per host at once
 *  • results last 14 days (works) / 7 days (doesn't) / 1 day (no answer at all); only expired or new ones are re-checked
 *  • a channel that fails to play is checked once more and hidden if it really doesn't answer
 *  • "no answer" only counts while other servers do answer: when this line itself is down, nothing is saved and the
 *    check waits until it is back
 *  • the favourites come first, then the Bangla groups, and a favourite's video itself is asked for, not only its playlist
 *  • goes on slowly while something plays (one small question at a time): the picture keeps the device and the line, and the
 *    check still gets to its end for someone who watches a lot
 *  • a channel the player got no picture from is dimmed for a day, also when its playlist answers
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

/** [works, when checked, how many ms the answer took (not in results saved before 22 Dec 2026), when the player got no picture from it] */
type Rec = [ok: 0 | 1, at: number, ms?: number, noPicture?: number];
/** a playlist that answers without a picture behind it: believed this long */
const NO_PICTURE_TTL = 864e5;
/** favourites are looked at again each day */
const FAV_TTL = 864e5;
/** 2: a playlist must really list video. Older "works" results still count, but are checked again.
 *  3: no result comes from a line that was down. Older "doesn't play" results are checked again. */
const RULES = 3;
/** a check: the answer time in ms · 'no' = the server answers but this channel doesn't play · 'silent' = no answer at all */
export type Probed = number | 'no' | 'silent';
/** [video]: ask for the channel's video too, not only its playlist */
export type Probe = (c: Channel, video?: boolean) => Promise<Probed>;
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

// ── a video or channel is playing: the check goes on slowly until it stops ──
/** calmMs: a picture that just started gets everything for itself · everyMs: then one question at a time, this far apart */
export const WATCH = { calmMs: 15_000, everyMs: 1000 };
let calmFrom = 0;
/** another channel starts in the open player, or its picture stopped: the check keeps off the line */
export const calmHealth = () => void (calmFrom = Date.now());
const players = new Set<unknown>();
let resume: (() => void)[] = [];
/** returns the release; call it when the playing stops */
export function holdHealth(): () => void {
  const me = {};
  players.add(me);
  calmHealth();
  subs.forEach((f) => f());
  return () => {
    if (!players.delete(me) || players.size) return;
    const go = resume;
    resume = [];
    go.forEach((f) => f());
    subs.forEach((f) => f());
  };
}
const nap = (ms: number) =>
  new Promise<void>((r) => {
    const t = setTimeout(r, ms);
    resume.push(() => (clearTimeout(t), r()));
  });
let turn: Promise<void> = Promise.resolve();
/** at once when nothing plays; else in turn, one at a time */
const whenIdle = () =>
  players.size
    ? (turn = turn.then(async () => {
        while (players.size) {
          const calm = calmFrom + WATCH.calmMs - Date.now();
          await nap(calm > 0 ? calm : WATCH.everyMs);
          if (calm <= 0) return;
        }
      }))
    : Promise.resolve();
/** a video or channel plays, also in the player on top of this page */
export const somethingPlays = () => players.size > 0;
/** React: true while the check goes slowly because something plays */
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
  answered.clear();
  fullPass = false;
  try {
    const j = await db.get<{ m: Record<string, Rec>; full: boolean; rules?: number }>('chhealth:' + forAsn);
    if (j?.m) m = j.m;
    fullPass = !!j?.full;
    const rules = j?.rules ?? 1;
    for (const v of Object.values(m)) {
      if (v[0] && rules < 2) v[1] = Math.min(v[1], Date.now() - OK_TTL);
      if (!v[0] && rules < 3) v[1] = Math.min(v[1], Date.now() - BAD_TTL);
    }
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
  const was = m[keyOf(c)];
  m[keyOf(c)] = typeof r === 'string' ? [0, r === 'silent' ? Date.now() - BAD_TTL + SILENT_TTL : Date.now()] : [1, Date.now(), Math.round(r)];
  // the playlist answered before too: only a picture takes this back
  if (typeof r === 'number' && was && noPicture(was)) m[keyOf(c)] = [1, Date.now(), Math.round(r), was[3]];
  saveSoon();
}
const noPicture = (v: Rec) => !!v[3] && Date.now() - v[3] < NO_PICTURE_TTL;
function saveSoon() {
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
export const playsHere = (c: Channel) => state(c) === true && !noPicture(m[keyOf(c)]);
/** how quickly it answered here: 0 fast · 1 normal (or not measured) · 2 slow. Steps, not exact times: those change every minute. */
export function speedHere(c: Channel): 0 | 1 | 2 {
  const ms = m[keyOf(c)]?.[2];
  return ms === undefined ? 1 : ms < 400 ? 0 : ms < 1200 ? 1 : 2;
}
/** a picture came: it plays here, whatever the check said */
export function channelPlayed(c: Channel) {
  if (!asn || playsHere(c)) return;
  m[keyOf(c)] = [1, Date.now(), 800]; // the time wasn't measured: "normal"
  saveSoon();
  emit();
}

/** The player tried this copy: no picture came, or ('slow') it stopped again and again. Its playlist can still answer, so the
 *  check alone would call it fine for ever: it is dimmed for a day, or counts as slow, and its other servers go first.
 *  Says nothing when this line may be down. */
export async function copyFailed(c: Channel, slow: boolean, probe: Probe, all: Channel[]) {
  const forAsn = asn;
  if (!asn || (await lineUp(probe, all)) !== true || asn !== forAsn) return;
  const v = m[keyOf(c)];
  if (v && !v[0] && fresh(v)) return; // known not to play here
  if (slow) {
    if (!v?.[0]) return;
    v[2] = Math.max(v[2] ?? 0, 5000);
  } else m[keyOf(c)] = [1, v?.[0] ? v[1] : Date.now() - OK_TTL, v?.[2] ?? 800, Date.now()]; // never checked: still due for its check
  saveSoon();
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
  await Promise.all(Array.from({ length: Math.max(1, n) }, worker));
}

/** as many questions at once as one server got before there were more workers */
const PER_HOST = 8;
/** like pool, in order, but a host with PER_HOST questions open is passed over until one is answered */
async function poolPerHost(items: Channel[], n: number, work: (c: Channel) => Promise<void>) {
  const queues = new Map<string, { left: { c: Channel; i: number }[]; open: number }>();
  items.forEach((c, i) => {
    const h = hostOf(c);
    let q = queues.get(h);
    if (!q) queues.set(h, (q = { left: [], open: 0 }));
    q.left.push({ c, i });
  });
  for (const q of queues.values()) q.left.reverse(); // taken from the end
  const worker = async () => {
    for (;;) {
      let next: { left: { c: Channel; i: number }[]; open: number } | undefined;
      for (const q of queues.values())
        if (q.left.length && q.open < PER_HOST && (!next || q.left[q.left.length - 1].i < next.left[next.left.length - 1].i)) next = q;
      if (!next) return; // the open hosts have their own workers
      next.open++;
      try {
        await work(next.left.pop()!.c);
      } catch {
        /* one bad channel never stops the rest */
      } finally {
        next.open--;
      }
    }
  };
  await Promise.all(Array.from({ length: Math.max(1, n) }, worker));
}

// ── is it the channel, or this line? ──
/** gatherMs: "no answer" results of this long are judged together · retryMs: how often a lost line is tried · giveUpMs: then the check stops */
export const LINE = { gatherMs: 1000, retryMs: 5000, giveUpMs: 120_000 };
/** servers a channel played from since the app opened (one channel each, with its answer time) */
const answered = new Map<string, { c: Channel; ms: number }>();
let judging: Promise<boolean | undefined> | null = null;
let downAt = -1;

function heard(c: Channel, r: Probed) {
  if (typeof r !== 'number') return;
  const h = hostOf(c);
  if (r < (answered.get(h)?.ms ?? Infinity)) answered.set(h, { c, ms: r });
}

/** the five quickest servers that are known to answer here. Mostly the ISP's own, so another network is noticed too. */
function witnesses(saved: Channel[]): Channel[] {
  const from = new Map(answered);
  if (!from.size)
    for (const c of saved) {
      const v = m[keyOf(c)];
      const ms = v?.[2] ?? 800;
      const h = hostOf(c);
      if (v?.[0] && ms < (from.get(h)?.ms ?? Infinity)) from.set(h, { c, ms });
    }
  return [...from.values()].sort((a, b) => a.ms - b.ms).slice(0, 5).map((x) => x.c);
}

async function askWitnesses(probe: Probe, saved: Channel[]): Promise<boolean | undefined> {
  const w = witnesses(saved);
  if (!w.length) return undefined;
  const r = await Promise.all(w.map((c) => probe(c).catch(() => 'silent' as const)));
  const up = r.filter((x) => x !== 'silent').length * 2 >= w.length;
  if (!up) downAt = Date.now();
  return up;
}

/**
 * Does this line work right now? At least half of the servers known to answer must answer; undefined = none known yet.
 * Asked after a channel stayed silent; calls that come together share one answer. [saved]: channels to look for known servers in.
 */
export function lineUp(probe: Probe, saved: Channel[] = []): Promise<boolean | undefined> {
  if (!judging)
    judging = new Promise<void>((r) => setTimeout(r, LINE.gatherMs)).then(() => {
      judging = null; // who comes from now on needs a newer answer
      return askWitnesses(probe, saved);
    });
  return judging;
}

/** check every copy without a fresh result; probe = can this copy be played here, and how fast does it answer.
 *  [many]: how many different hosts, then how many channels, are asked at the same time
 *  [order]: 0 = a favourite, checked before everything else and each day · the others lowest first */
export async function runHealth(copies: Channel[], probe: Probe, many: number | { hosts: number; channels: number }, order: (c: Channel) => number = () => 1) {
  if (running || !copies.length || !asn) return;
  const atOnce = typeof many === 'number' ? { hosts: many, channels: many } : many;
  const asnAtStart = asn;
  const todo = copies.filter((c) => {
    const v = m[keyOf(c)];
    return !v || !fresh(v) || (Date.now() - v[1] > FAV_TTL && order(c) === 0);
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
  let stopped = false; // the line stayed away: what is left waits for the next check
  let back: Promise<void> | null = null;
  const lineBack = () =>
    (back ??= (async () => {
      const until = Date.now() + LINE.giveUpMs;
      while (Date.now() < until && asn === asnAtStart) {
        await new Promise((r) => setTimeout(r, LINE.retryMs));
        if (await askWitnesses(probe, [])) return;
      }
      stopped = true;
    })().finally(() => (back = null)));
  /** a result that can be trusted; undefined = no server has answered yet, so nobody can say */
  const check = async (c: Channel, video = false): Promise<Probed | undefined> => {
    for (;;) {
      await whenIdle();
      if (back) await back;
      if (stopped || asn !== asnAtStart) throw new Error('network changed or lost');
      const t0 = Date.now();
      const r = await probe(c, video);
      if (r !== 'silent') {
        heard(c, r);
        return r;
      }
      const up = await lineUp(probe);
      if (up === undefined) return undefined;
      if (up && downAt < t0) return r;
      if (!up) await lineBack();
    }
  };
  let done = 0;
  const total = todo.length;
  const tick = (n: number) => {
    done += n;
    progress = [done, total];
    // the list and its counts move on every second and a half: often enough to watch, rarely enough to stay smooth
    // (while something plays the list isn't what is looked at: redrawing thousands of channels would disturb the picture)
    if (Date.now() - lastEmit >= (players.size ? 15_000 : 1500)) emit();
    else subs.forEach((f) => f());
  };
  progress = [0, total];
  emit();
  try {
    const others: Channel[] = todo.filter((c) => order(c) !== 0);
    await poolPerHost(todo.filter((c) => order(c) === 0), atOnce.channels, async (c) => {
      const r = await check(c, true);
      if (r === undefined) return void others.push(c);
      mark(c, r);
      tick(1);
    });
    emit();
    const byHost = new Map<string, Channel[]>();
    for (const c of others) {
      const h = hostOf(c);
      const l = byHost.get(h);
      if (l) l.push(c);
      else byHost.set(h, [c]);
    }
    const hosts = [...byHost.values()].sort((a, b) => b.length - a.length);
    const perChannel: Channel[] = [];
    const later: Channel[][] = [];
    const sample = async (list: Channel[]) => {
      if (stopped || asn !== asnAtStart) return;
      // a silent host is out after 2; one that answers gets up to 8, spread over its list (a few channels are always off air)
      const step = Math.max(1, Math.floor(list.length / 8));
      const spread = list.length > 8 ? Array.from({ length: 8 }, (_, i) => list[i * step]) : list;
      const samples: Channel[] = [];
      let alive = false;
      let silent = 0;
      // the first two together
      for (let i = 0; i < spread.length && !alive && silent < 2; i += i ? 1 : 2) {
        const pair = spread.slice(i, i ? i + 1 : 2);
        const got = await Promise.all(pair.map((s) => check(s)));
        if (got.includes(undefined) && !got.some((r) => typeof r === 'number')) return void later.push(list);
        got.forEach((r, n) => {
          if (r === undefined) return; // the other one answered: this one is asked again with the rest
          samples.push(pair[n]);
          mark(pair[n], r);
          tick(1);
          if (r === 'silent') silent++;
          if (typeof r === 'number') alive = true;
        });
      }
      const rest = list.filter((c) => !samples.includes(c) || (alive && !m[keyOf(c)]));
      if (!alive) {
        for (const c of rest) mark(c, 'silent');
        tick(rest.length);
      } else perChannel.push(...rest);
    };
    await pool(hosts, atOnce.hosts, sample);
    // silent before any other server had answered: asked again now that some did
    if (answered.size) await pool(later.splice(0), atOnce.hosts, sample);
    perChannel.sort((a, b) => order(a) - order(b));
    await poolPerHost(perChannel, atOnce.channels, async (c) => {
      if (stopped || asn !== asnAtStart) return;
      const v = m[keyOf(c)];
      if (!(v && fresh(v))) {
        const r = await check(c);
        if (r === undefined) return;
        mark(c, r);
      }
      tick(1);
    });
    if (asn === asnAtStart && !stopped && !later.length) fullPass = true;
    dirty = true;
    await flush();
  } finally {
    running = false;
    runs++;
    progress = null;
    emit();
  }
}

/** the player could not play it: check once more, hide it here if it really doesn't answer.
 *  false = this line may be down, so nothing was decided. [all]: every channel, to find servers known to answer */
export async function channelFailed(copies: Channel[], probe: Probe, all: Channel[] = copies): Promise<boolean> {
  const silent: Channel[] = [];
  for (const c of copies) {
    const r = await probe(c);
    if (r === 'no') mark(c, r);
    else if (r === 'silent') silent.push(c);
  }
  const sure = !silent.length || (await lineUp(probe, all)) === true;
  if (sure) for (const c of silent) mark(c, 'silent');
  emit();
  return sure;
}
