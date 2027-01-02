/**
 * Automatic problem reports: notices a crash, a blank page, a frozen app, a video that doesn't play, a dead button
 * or a search with no answer, keeps the last ~20 steps on this device, and sends one small report (at most two
 * requests a day). What may be in it: packages/core/src/problems.ts. Off with Settings → problem reports.
 * Nothing here may slow the app or break it: every handler is small and swallows its own errors.
 */
import { registerPlugin } from '@capacitor/core';
import { DeadPress, isNoise, ProblemBook, problemsOn, type ProblemKind } from '@janala/core';
import { directory } from './directory';
import { keyOfText } from './i18n';
import { isAndroid, isTV, platform } from './platform';
import { settings } from './settings';
import { bdDay, deviceModel } from './usage';
import { APP_VERSION } from './version';

const get = (k: string) => {
  try {
    return localStorage.getItem(k);
  } catch {
    return null;
  }
};
const put = (k: string, v: string) => {
  try {
    localStorage.setItem(k, v);
  } catch {
    /* storage full / private mode */
  }
};

let book: ProblemBook | null = null;
/** the steps and version before the last time the app closed: they belong to a crash that is only known at the next start */
let before: string[] = [];
let beforeVer = '';
const enabled = () => settings.get().shareProblems ?? settings.get().shareStats !== false;
const mayRun = APP_VERSION !== 'dev' || get('janala:dev') === '1';

/** the screen, without what is on it: "#/title/…" → "title" */
const place = () => /^#\/([a-z]+)/.exec(location.hash)?.[1] ?? 'home';

let stepT = 0;
/** one step of the trail: fixed words only, never a title or typed text */
export function step(word: string) {
  if (!book || !enabled()) return;
  book.step(word);
  if (stepT) return;
  stepT = window.setTimeout(() => {
    stepT = 0;
    put('janala:steps', JSON.stringify(book?.steps ?? []));
  }, 2000);
}

let burst = 0;
let burstAt = 0;
export function problem(kind: ProblemKind, detail: string, stack?: string, at?: { place?: string; steps?: string[]; ver?: string }) {
  try {
    if (!book || !enabled()) return;
    detail = detail.replace(/^(Uncaught )?(\(in promise\) )?/, '');
    // an error that repeats without end must not keep the storage busy
    if (Date.now() - burstAt > 60_000) burst = 0;
    if (!burst++) burstAt = Date.now();
    if (burst > 20) return;
    book.add({ kind, detail, stack, place: at?.place ?? place(), steps: at?.steps, ver: at?.ver });
    if (!flushT) flushT = window.setTimeout(() => ((flushT = 0), flush()), 20_000);
  } catch {
    /* a report must never be a problem itself */
  }
}

/** Settings → switched off: what was collected is thrown away */
export function setProblemReports(on: boolean) {
  settings.set({ shareProblems: on });
  if (!on) {
    book?.clear();
    put('janala:steps', '[]');
  }
}

let flushT = 0;
let busy = false;
function flush() {
  if (!book || busy || navigator.onLine === false) return;
  // only when the server said (in the daily hello) that it takes reports
  if (get('janala:problems-ok') !== '1') return;
  if (!problemsOn(settings.get().shareProblems, settings.get().shareStats, get('janala:problems-from') ?? '', bdDay())) return;
  const items = book.due();
  if (!items.length) return;
  busy = true;
  book.sending();
  const p = platform();
  const ua = navigator.userAgent;
  const plat = p === 'android' ? (isTV() ? 'android-tv' : 'android') : p === 'hub' ? 'pc' : p === 'web' && /iPhone|iPad/.test(ua) ? 'ios' : p;
  const engine = /(Chrome|Firefox)\/\d+/.exec(ua)?.[0] ?? /Version\/\d+/.exec(ua)?.[0] ?? '';
  void directory
    .problems({ app: 'normal', ver: APP_VERSION, plat, model: deviceModel(), engine, items })
    .then((r) => (r?.ok ? book?.sent(items, r.wait ?? 12) : book?.later(r?.wait ?? 24)))
    .catch(() => book?.later(24))
    .finally(() => (busy = false));
}

// ── what is noticed ──────────────────────────────────────────────────────────

const press = new DeadPress();
let observer: MutationObserver | null = null;
let deadT = 0;
const reacted = () => {
  press.reacted = true;
};

let look = '';
const lookOf = (el: Element) => `${location.hash}|${el.className}|${el.innerHTML.length}|${document.getElementsByTagName('*').length}`;
/** the menu item of the page you are already on: nothing to do there */
const isCurrent = (el: Element) => !!el.closest('nav') && !!el.querySelector('.bg-brand');

/** a name for a button that says nothing about the film on it: its fixed word, or its icon */
function nameOf(el: Element): string {
  const word = keyOfText((el.textContent ?? '').slice(0, 80)) || keyOfText(el.getAttribute('aria-label') ?? '');
  if (word) return word;
  const icon = /lucide-([a-z0-9-]+)/.exec(el.querySelector('svg')?.getAttribute('class') ?? '')?.[1];
  if (icon) return 'icon ' + icon;
  // its look tells a poster card from a chip; what is written on it stays out
  const look = Array.from(el.classList).filter((c) => /^[a-z][\w-]*$/.test(c)).slice(0, 4);
  return [el.tagName.toLowerCase(), ...look].join(' ');
}

function onPress(target: Element | null, how: 'ok' | 'tap') {
  if (!target || !enabled() || /^(INPUT|TEXTAREA|SELECT|VIDEO|HTML|BODY)$/.test(target.tagName)) return;
  let el = target.closest('button,a,[role="button"],.is-focused');
  if (!el && getComputedStyle(target).cursor === 'pointer') el = target;
  if (!el) return;
  const name = nameOf(el);
  step(`${how} ${name}`);
  const n = press.press(el, Date.now());
  // the first press: only a cheap look at the page, compared at the second one
  if (n === 1) {
    look = lookOf(el);
    return;
  }
  if (look !== lookOf(el) || isCurrent(el)) press.reacted = true;
  // only from the second quick press on, so normal use costs nothing
  if (!observer) {
    observer = new MutationObserver(reacted);
    observer.observe(document.documentElement, { subtree: true, childList: true, characterData: true, attributes: true });
    document.addEventListener('scroll', reacted, { capture: true, passive: true });
  }
  clearTimeout(deadT);
  const at = place();
  deadT = window.setTimeout(() => {
    observer?.disconnect();
    observer = null;
    document.removeEventListener('scroll', reacted, true);
    if (press.dead() && at === place() && document.visibilityState === 'visible') problem('button', `no reaction: ${how} ${name}`);
    press.reset();
  }, 1600);
}

let pageT = 0;
function onPage() {
  step('open ' + place());
  clearTimeout(pageT);
  const at = place();
  if (at === 'play') return; // black on purpose while the native player is open; the video has its own check
  pageT = window.setTimeout(() => {
    if (document.visibilityState !== 'visible' || at !== place()) return;
    const root = document.getElementById('root');
    if (root && !(root.textContent ?? '').trim() && !root.querySelector('img,video,canvas,svg')) problem('blank', 'empty page');
    else if (document.querySelector('[data-page-loader]')) problem('load', 'page still loading after 20 s');
  }, 20_000);
}

/** film or channel on screen: is the picture there, and does it move? Every 5 s, only on the player pages. */
let vSrc = '';
let vAt = -1;
let vStill = 0;
let vMoved = 0;
let vTold = false;
function watchVideo() {
  if (!/^(play|live)$/.test(place()) || document.visibilityState !== 'visible') return;
  const v = document.querySelector('video');
  if (!v) return;
  const src = v.currentSrc || v.src;
  if (src !== vSrc) {
    vSrc = src;
    vAt = -1;
    vStill = vMoved = 0;
    vTold = false;
  }
  if (v.paused || v.ended || v.seeking || !v.currentTime || vTold) return;
  if (v.currentTime === vAt) vStill++;
  else {
    vStill = 0;
    vMoved++;
  }
  vAt = v.currentTime;
  const frames = v.getVideoPlaybackQuality?.().totalVideoFrames;
  const live = place() === 'live';
  // (live: a radio channel has no picture at all, only a picture that is known but never drawn counts)
  if (vMoved >= 3 && (v.videoWidth === 0 ? !live : frames === 0)) {
    vTold = true;
    problem('video-black', v.videoWidth === 0 ? 'sound, no picture' : 'no frame drawn');
  } else if (vStill >= 6 && !live) {
    // live TV moves to another server by itself; for a film 30 s without a move is a problem
    vTold = true;
    problem('video-stuck', `stopped 30 s, ready ${v.readyState}, network ${v.networkState}`);
  }
}

/** a film whose every copy failed (PlayerPage) */
export function videoFailed(why: string, url: string, engine: string, started: boolean) {
  // of the address only the kind of file is kept
  const format = /\.(mkv|mp4|avi|webm|mov|m4v|ts|m3u8|flv|wmv)(?:[?#]|$)/i.exec(url)?.[1].toLowerCase() ?? 'other';
  problem(started ? 'video-stuck' : 'video-start', `${engine} ${format}: ${why.replace(/^error:?/, '') || 'failed'}`, undefined, { place: 'play' });
}

/** Live TV: single dead channels are normal, three in a row with none playing are not */
let deadChannels = 0;
export function channelResult(ok: boolean) {
  if (ok) deadChannels = 0;
  else if (navigator.onLine !== false) {
    step('channel failed');
    if (++deadChannels === 3) problem('video-start', '3 channels in a row did not play', undefined, { place: 'live' });
  }
}

interface NativeNote {
  kind: ProblemKind;
  detail: string;
  stack?: string;
}
const Native = registerPlugin<{ take(): Promise<{ notes: NativeNote[] }> }>('Problems');
/** Android: crashes and "not responding" of the whole app, and what the native players noticed */
async function takeNative(start: boolean) {
  try {
    for (const n of (await Native.take()).notes)
      problem(n.kind, n.detail, n.stack, { place: n.kind.startsWith('video') ? 'play' : 'app', steps: start ? before : undefined, ver: start ? beforeVer || undefined : undefined });
  } catch {
    /* an older app version */
  }
}

export function startProblems() {
  try {
    if (!mayRun) return;
    if (!get('janala:problems-from')) put('janala:problems-from', bdDay());
    book = new ProblemBook(() => get('janala:problems'), (v) => put('janala:problems', v), APP_VERSION, bdDay);
    try {
      before = (JSON.parse(get('janala:steps') || '[]') as unknown[]).map(String);
    } catch {
      /* none */
    }
    beforeVer = get('janala:steps-ver') ?? '';
    put('janala:steps-ver', APP_VERSION);
    step(`start ${APP_VERSION}`);

    window.addEventListener('error', (e) => {
      if (e.message && !isNoise(e.message, e.error?.stack)) problem('error', e.message, e.error?.stack);
    });
    window.addEventListener('unhandledrejection', (e) => {
      const r = e.reason as { name?: string; message?: string; stack?: string } | undefined;
      const msg = r?.message ? `${r.name ?? 'Error'}: ${r.message}` : '';
      // only real errors with a place in our code: a refused server or a cancelled request is no fault
      if (r?.stack && !isNoise(r.message ?? '', r.stack) && r.name !== 'AbortError') problem('error', msg, r.stack);
    });

    let lastOk = 0;
    window.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter' || e.repeat) return;
      lastOk = Date.now();
      onPress(document.querySelector('.is-focused') ?? document.activeElement, 'ok');
    }, true);
    // OK on a focused button also makes a click: count it once
    window.addEventListener('click', (e) => void (Date.now() - lastOk > 400 && onPress(e.target as Element | null, 'tap')), true);

    window.addEventListener('hashchange', onPage);
    onPage();

    // frozen: this small clock itself stood still. Longer than a minute = the device slept.
    let tick = Date.now();
    let shownAt = Date.now();
    document.addEventListener('visibilitychange', () => {
      shownAt = Date.now();
      step(document.visibilityState === 'visible' ? 'app shown' : 'app hidden');
      if (document.visibilityState === 'visible' && isAndroid()) void takeNative(false);
    });
    let n = 0;
    window.setInterval(() => {
      const now = Date.now();
      const gap = now - tick - 2500;
      tick = now;
      const focused = !document.hasFocus || document.hasFocus();
      if (gap > 8000 && gap < 60_000 && document.visibilityState === 'visible' && focused && now - shownAt > gap + 5000) {
        // coming back from the background or an OS overlay looks the same, and that news may arrive a moment later
        const seen = shownAt;
        window.setTimeout(() => {
          const stillFocused = document.visibilityState === 'visible' && (!document.hasFocus || document.hasFocus());
          if (seen === shownAt && stillFocused) problem('freeze', 'screen frozen for ' + (gap < 20_000 ? '8-20 s' : '20-60 s'));
        }, 1500);
      }
      if (++n % 2 === 0) watchVideo();
      if (n % 720 === 0) flush(); // every half hour
    }, 2500);

    // the last start never reached the first screen
    const fail = get('janala:start-fail');
    if (fail) {
      localStorage.removeItem('janala:start-fail');
      problem('start', fail, undefined, { place: 'app', steps: [] });
    }
    // Samsung / LG: an update that didn't start there (the loader went back to the older copy)
    const bad = get('janala:tv-bad');
    if (bad && bad !== get('janala:tv-bad-told')) {
      put('janala:tv-bad-told', bad);
      problem('start', 'an update did not start on this TV', undefined, { place: 'app', steps: [], ver: /\d+\.\d+\.\d+/.exec(bad)?.[0] });
    }
    if (isAndroid()) void takeNative(true);
    window.setTimeout(flush, 30_000);
  } catch {
    /* no reports, the app works as always */
  }
}
