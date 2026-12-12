/**
 * Janala's signature intro sound ("cinematic"): a whoosh as the shutters open,
 * a warm pad, a deep boom and a light sparkle as the play button appears.
 * Original audio made by scripts/make-intro-sounds.py — no third-party samples.
 * Uses native HTMLAudio on Smart TVs (instant hardware decode, no Web Audio lag/skip)
 * and Web Audio with HTMLAudio fallback on web browsers.
 */
import { isTV } from './platform';
import { settings } from './settings';

let ctx: AudioContext | null = null;
let buffer: Promise<AudioBuffer | null> | null = null;

function introUrl(): string {
  const base = import.meta.env.BASE_URL || './';
  return `${base.endsWith('/') ? base : base + '/'}intro.mp3`;
}

function playHtmlAudio(): Promise<boolean> {
  if (typeof Audio === 'undefined') return Promise.resolve(false);
  try {
    const el = new Audio(introUrl());
    el.volume = 0.85;
    const p = el.play();
    if (p && typeof p.then === 'function') {
      return p.then(() => true).catch(() => false);
    }
    return Promise.resolve(true);
  } catch {
    return Promise.resolve(false);
  }
}

function audio(): AudioContext | null {
  try {
    const C = window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!C) return null;
    ctx ??= new C();
    return ctx;
  } catch {
    return null;
  }
}

function load(a: AudioContext): Promise<AudioBuffer | null> {
  const url = introUrl();
  // TV apps run from file://, where fetch() is refused but XHR still reads the packaged file
  const xhr = () =>
    new Promise<ArrayBuffer>((ok, fail) => {
      const x = new XMLHttpRequest();
      x.open('GET', url);
      x.responseType = 'arraybuffer';
      x.onload = () => (x.response ? ok(x.response as ArrayBuffer) : fail());
      x.onerror = fail;
      x.send();
    });
  buffer ??= (location.protocol === 'file:' ? xhr() : fetch(url).then((r) => (r.ok ? r.arrayBuffer() : Promise.reject())))
    .then(
      (data) =>
        new Promise<AudioBuffer>((ok, fail) => {
          // callback form also works on older Safari / TV webviews
          const p = a.decodeAudioData(data, ok, fail);
          if (p && typeof p.then === 'function') p.then(ok, fail);
        }),
    )
    .catch(() => {
      buffer = null; // allow a retry next time
      return null;
    });
  return buffer;
}

/** Plays the intro. Safe to call anywhere: silently does nothing if sound is off or blocked. */
export function playIntroSound(delay = 0) {
  if (!settings.get().introSound) return;

  // Smart TVs (Samsung Tizen, LG webOS) decode HTML5 <audio> via hardware without the slow
  // Web Audio decodeAudioData delay that previously caused silent skips on TV boot.
  if (isTV() || location.protocol === 'file:') {
    const startHtml = () => {
      void playHtmlAudio().then((ok) => {
        if (!ok) playWebAudio(delay);
      });
    };
    if (delay > 0) window.setTimeout(startHtml, Math.round(delay * 1000));
    else startHtml();
    return;
  }

  playWebAudio(delay);
}

function playWebAudio(delay = 0) {
  const a = audio();
  if (!a) {
    void playHtmlAudio();
    return;
  }
  const start = performance.now();
  Promise.all([load(a), a.state === 'suspended' ? a.resume().catch(() => {}) : null]).then(([buf]) => {
    if (!buf || a.state !== 'running') {
      void playHtmlAudio();
      return;
    }
    // allow up to 1.8s decode slack on slower TVs/phones before skipping
    const late = (performance.now() - start) / 1000 - delay;
    if (late > 1.8) return;
    const src = a.createBufferSource();
    src.buffer = buf;
    const g = a.createGain();
    g.gain.value = 0.85;
    src.connect(g).connect(a.destination);
    if (late > 0) src.start(a.currentTime, late);
    else src.start(a.currentTime - late);
  });
}

/** Browsers only allow sound after a tap/click: call this from the first interaction. */
export function unlockAudio() {
  const a = audio();
  if (!a) return;
  if (a.state === 'suspended') a.resume().catch(() => {});
  load(a);
}
