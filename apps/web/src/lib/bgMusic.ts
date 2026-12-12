import { settings } from './settings';

/**
 * Mild looping background theme music for Janala (Web, PC Hub, Android, Samsung Tizen, LG webOS).
 * - Starts automatically when the app opens (on strict browsers that block autoplay before
 *   the first gesture, unlocks seamlessly on the user's very first tap, click, or key press).
 * - Automatically pauses during video playback (/play), Live TV (/live), in-app trailers,
 *   or when the app/tab goes to the background, and smoothly fades back in when browsing.
 */
const VOL_MAP: Record<'low' | 'med' | 'high', number> = {
  low: 0.10,
  med: 0.20,
  high: 0.34,
};

function targetVolume(): number {
  const lv = settings.get().bgMusicVol;
  return VOL_MAP[lv] ?? VOL_MAP.med;
}
const FADE_MS = 650;

let audio: HTMLAudioElement | null = null;
let initialized = false;
let unlocked = false;
let readyToStart = false;
let routeBlocked = false;
let modalPauseCount = 0;
let docHidden = typeof document !== 'undefined' ? document.hidden : false;
let fadeTimer: ReturnType<typeof setInterval> | null = null;

function ensureAudio(): HTMLAudioElement | null {
  if (typeof Audio === 'undefined') return null;
  if (!audio) {
    try {
      const el = new Audio('./ambient.mp3');
      el.loop = true;
      el.preload = 'auto';
      el.volume = 0;
      audio = el;
    } catch {
      return null;
    }
  }
  return audio;
}

function clearFade() {
  if (fadeTimer !== null) {
    clearInterval(fadeTimer);
    fadeTimer = null;
  }
}

function fadeTo(el: HTMLAudioElement, target: number, onDone?: () => void) {
  clearFade();
  const start = el.volume;
  const diff = target - start;
  if (Math.abs(diff) < 0.005) {
    el.volume = target;
    onDone?.();
    return;
  }
  const steps = 12;
  const stepMs = Math.max(20, Math.round(FADE_MS / steps));
  let i = 0;
  fadeTimer = setInterval(() => {
    i++;
    const next = start + (diff * i) / steps;
    try {
      el.volume = Math.max(0, Math.min(1, next));
    } catch {
      /* ignore */
    }
    if (i >= steps) {
      clearFade();
      try {
        el.volume = Math.max(0, Math.min(1, target));
      } catch {
        /* ignore */
      }
      onDone?.();
    }
  }, stepMs);
}

function shouldPlay(): boolean {
  return readyToStart && settings.get().bgMusic && !routeBlocked && modalPauseCount <= 0 && !docHidden;
}

function sync(immediate = false) {
  const el = ensureAudio();
  if (!el) return;

  const target = targetVolume();
  if (shouldPlay()) {
    if (el.paused) {
      el.volume = immediate ? target : 0;
      const p = el.play();
      if (p && typeof p.then === 'function') {
        p.then(() => {
          unlocked = true;
          if (!immediate && shouldPlay()) fadeTo(el, targetVolume());
        }).catch(() => {
          /* Browser autoplay policy blocked before first user gesture; unlock listener will start it */
        });
      } else {
        unlocked = true;
        if (!immediate) fadeTo(el, targetVolume());
      }
    } else if (Math.abs(el.volume - target) > 0.01) {
      fadeTo(el, target);
    }
  } else {
    clearFade();
    if (!el.paused) {
      try {
        el.pause();
        el.volume = 0;
      } catch {
        /* ignore */
      }
    }
  }
}

function onFirstGesture() {
  if (unlocked) return;
  readyToStart = true;
  if (!shouldPlay()) return;
  sync(false);
}

export function initBgMusic() {
  if (initialized || typeof window === 'undefined') return;
  initialized = true;

  // Give the short splash intro chime (~1.5s) a moment to finish before fading in ambient music
  const delay = settings.get().introSound ? 1800 : 250;
  window.setTimeout(() => {
    readyToStart = true;
    sync(false);
  }, delay);

  settings.subscribe(() => {
    sync(false);
  });

  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', () => {
      docHidden = document.hidden;
      sync(false);
    });
  }

  // Unlock audio on first user interaction for strict desktop/mobile browsers
  const events: (keyof WindowEventMap)[] = ['pointerdown', 'keydown', 'touchstart', 'click'];
  const handler = () => {
    onFirstGesture();
    if (unlocked) {
      events.forEach((ev) => window.removeEventListener(ev, handler, true));
    }
  };
  events.forEach((ev) => window.addEventListener(ev, handler, { capture: true, passive: true }));
}

export function setBgMusicRoute(pathname: string) {
  routeBlocked = pathname.startsWith('/play') || pathname.startsWith('/live');
  sync(false);
}

export function pauseBgMusic() {
  modalPauseCount++;
  sync(false);
}

export function resumeBgMusic() {
  modalPauseCount = Math.max(0, modalPauseCount - 1);
  sync(false);
}

export function toggleBgMusic() {
  const next = !settings.get().bgMusic;
  readyToStart = true;
  settings.set({ bgMusic: next });
  if (next) sync(false);
}
