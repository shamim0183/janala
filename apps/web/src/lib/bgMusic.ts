import { settings } from './settings';

/**
 * Mild looping background theme music for Janala (Web, PC Hub, Android, Samsung Tizen, LG webOS).
 * - Starts automatically when the app opens (on strict browsers, unlocks on the first gesture).
 * - Auto-pauses during video playback (/play), Live TV (/live), in-app trailers, the Android player, or when hidden.
 * - Smart idle auto-pause: smoothly fades out after 2.5 minutes of inactivity so it never feels
 *   repetitive when the TV/PC is left open, and gently resumes on the next remote/tap/scroll.
 */
const VOL_MAP: Record<'low' | 'med' | 'high', number> = {
  low: 0.10,
  med: 0.20,
  high: 0.34,
};
const FADE_MS = 650;
const IDLE_MS = 150_000; // 2.5 minutes

function targetVolume(): number {
  const lv = settings.get().bgMusicVol;
  return VOL_MAP[lv] ?? VOL_MAP.med;
}

let audio: HTMLAudioElement | null = null;
let initialized = false;
let unlocked = false;
let readyToStart = false;
let routeBlocked = false;
let modalPauseCount = 0;
/** the Android app's own video player is open on top of the page */
let playerOpen = false;
export const androidPlayerOpen = () => playerOpen;
let docHidden = typeof document !== 'undefined' ? document.hidden : false;
let isIdle = false;
let lastActivityAt = 0;
let idleTimer: ReturnType<typeof setTimeout> | null = null;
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
  return readyToStart && settings.get().bgMusic && !routeBlocked && !playerOpen && modalPauseCount <= 0 && !docHidden && !isIdle;
}

function scheduleIdle() {
  if (idleTimer !== null) clearTimeout(idleTimer);
  idleTimer = setTimeout(() => {
    idleTimer = null;
    if (isIdle) return;
    isIdle = true;
    const el = audio;
    if (el && !el.paused) {
      fadeTo(el, 0, () => {
        if (!shouldPlay()) {
          try {
            el.pause();
          } catch {
            /* ignore */
          }
        }
      });
    }
  }, IDLE_MS);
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

function onUserActivity() {
  const now = Date.now();
  // Fast-path throttle: zero work during rapid TV D-pad presses or scrolling
  if (!isIdle && unlocked && now - lastActivityAt < 2500) return;
  lastActivityAt = now;

  const wasIdle = isIdle;
  isIdle = false;
  scheduleIdle();

  if (!unlocked) {
    readyToStart = true;
    if (shouldPlay()) sync(false);
  } else if (wasIdle) {
    sync(false);
  }
}

export function initBgMusic() {
  if (initialized || typeof window === 'undefined') return;
  initialized = true;
  scheduleIdle();

  // Give the short splash intro chime (~1.5s) a moment to finish before fading in ambient music
  const delay = settings.get().introSound ? 1800 : 250;
  window.setTimeout(() => {
    readyToStart = true;
    sync(false);
  }, delay);

  // Android says when its player opens and closes (NativePlayerPlugin.pageQuiet)
  window.addEventListener('janala-player', (e) => {
    playerOpen = (e as CustomEvent<boolean>).detail;
    sync(false);
  });

  settings.subscribe(() => {
    isIdle = false;
    scheduleIdle();
    sync(false);
  });

  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', () => {
      docHidden = document.hidden;
      if (!docHidden) {
        isIdle = false;
        scheduleIdle();
      }
      sync(false);
    });
  }

  // Passive listeners for browser autoplay unlock + smart 2.5-min idle reset (zero scroll/remote lag)
  const events: (keyof WindowEventMap)[] = ['pointerdown', 'keydown', 'wheel', 'touchstart', 'click'];
  events.forEach((ev) => window.addEventListener(ev, onUserActivity, { capture: true, passive: true }));
}

export function setBgMusicRoute(pathname: string) {
  routeBlocked = pathname.startsWith('/play') || pathname.startsWith('/live');
  if (!routeBlocked) {
    isIdle = false;
    scheduleIdle();
  }
  sync(false);
}

export function pauseBgMusic() {
  modalPauseCount++;
  sync(false);
}

export function resumeBgMusic() {
  modalPauseCount = Math.max(0, modalPauseCount - 1);
  if (modalPauseCount === 0) {
    isIdle = false;
    scheduleIdle();
  }
  sync(false);
}

export function toggleBgMusic() {
  const next = !settings.get().bgMusic;
  readyToStart = true;
  isIdle = false;
  scheduleIdle();
  settings.set({ bgMusic: next });
  if (next) sync(false);
}
