/**
 * Live presence ("এখন অনলাইন ও কী চলছে") — sends lightweight RAM-only pings to /v1/live.
 *
 * বাংলা নোট: Settings → "নাম-পরিচয়হীন পরিসংখ্যান" চালু থাকলে অ্যাপ খোলা বা প্লে শুরু/বদল
 * হলে এবং প্রতি ৩ মিনিটে (সার্ভারের নির্দেশ অনুযায়ী) ১ বার ছোট পিং পাঠায়।
 * বন্ধ করলে সাথে সাথে { state: 'off' } পাঠিয়ে থেমে যায়। কোনো লিংক বা পাসওয়ার্ড কখনো পাঠায় না।
 *
 * বদলাতে চাইলে:
 * - DEFAULT_NEXT_SEC: সার্ভার আলাদা সময় না জানালে কত সেকেন্ড পরপর পিং যাবে (ডিফল্ট ১৮০ সে.)
 * - FLIP_DEBOUNCE_MS: চ্যানেল দ্রুত পাল্টালে কত মিলিসেকেন্ড অপেক্ষা করে শেষ চ্যানেলটা পাঠাবে
 */
import { devId, sendLivePing, statsAllowed } from './directory';
import { deviceModel, isTestMachine, usagePlatform } from './usage';
import { APP_VERSION } from './version';

export type LiveKind = 'movie' | 'series' | 'live' | 'browse';

export interface LiveActivity {
  kind: LiveKind;
  title?: string;
  sub?: string;
  /** True while Android native player (libVLC/Exo) is foregrounded and WebView is hidden. */
  native?: boolean;
}

const DEFAULT_NEXT_SEC = 180;
const MIN_NEXT_SEC = 120;
const MAX_NEXT_SEC = 600;
const FLIP_DEBOUNCE_MS = 2500;
const CLEAR_DEBOUNCE_MS = 1500;

let started = false;
let nextSec = DEFAULT_NEXT_SEC;
let lastPingAt = 0;
let lastSentKey = '';
let current: { kind: LiveKind; title: string; sub: string; native: boolean } = {
  kind: 'browse',
  title: '',
  sub: '',
  native: false,
};
let hbTimer: number | null = null;
let sendTimer: number | null = null;
let clearTimer: number | null = null;

/** Strip URLs or secret-looking query params so personal links never leave the device. */
export function cleanLiveText(raw: string | undefined, maxLen: number): string {
  const s = (raw ?? '')
    .replace(/[\u0000-\u001f\u007f]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  if (!s) return '';
  if (/\b(?:https?|ftp|rtsp|rtmp):\/\//i.test(s)) return '';
  if (/(?:token|pass|password|username|auth|secret|key)\s*=/i.test(s)) return '';
  return s.slice(0, maxLen);
}

function actKey(a: { kind: LiveKind; title: string; sub: string }): string {
  return `${a.kind}|${a.title}|${a.sub}`;
}

function scheduleHeartbeat() {
  if (hbTimer !== null) window.clearTimeout(hbTimer);
  hbTimer = window.setTimeout(() => {
    hbTimer = null;
    if (!started) return;
    const activeVisible = document.visibilityState === 'visible' || current.native;
    if (activeVisible && statsAllowed()) {
      void flushPing(true);
    }
    scheduleHeartbeat();
  }, nextSec * 1000);
}

async function flushPing(force = false): Promise<void> {
  if (isTestMachine()) return;
  if (!statsAllowed()) return;
  const dev = devId();
  if (!dev) return;
  const k = actKey(current);
  const now = Date.now();
  if (!force && k === lastSentKey && now - lastPingAt < nextSec * 1000 * 0.8) return;
  lastSentKey = k;
  lastPingAt = now;
  const r = await sendLivePing({
    dev,
    plat: usagePlatform(),
    model: deviceModel(),
    ver: APP_VERSION,
    kind: current.kind,
    title: current.kind === 'browse' ? '' : current.title,
    sub: current.kind === 'browse' ? '' : current.sub,
  });
  if (r && typeof r.nextSec === 'number' && Number.isFinite(r.nextSec)) {
    const clamped = Math.max(MIN_NEXT_SEC, Math.min(MAX_NEXT_SEC, Math.round(r.nextSec)));
    if (clamped !== nextSec) {
      nextSec = clamped;
      if (started) scheduleHeartbeat();
    }
  }
}

function sendOff(keepalive = false) {
  if (isTestMachine()) return;
  const dev = devId();
  if (!dev) return;
  lastSentKey = '';
  void sendLivePing({ dev, state: 'off' }, keepalive);
}

/** Update what this device is currently doing (movie, series, live TV, or browse). */
export function setLiveActivity(act: LiveActivity): void {
  if (clearTimer !== null) {
    window.clearTimeout(clearTimer);
    clearTimer = null;
  }
  const kind: LiveKind = act.kind;
  const title = kind === 'browse' ? '' : cleanLiveText(act.title, 90);
  const sub = kind === 'browse' ? '' : cleanLiveText(act.sub, 40);
  const native = !!act.native;
  const prevKey = actKey(current);
  current = { kind, title, sub, native };
  const nextKey = actKey(current);
  if (nextKey === prevKey && lastSentKey === nextKey) return;

  if (sendTimer !== null) {
    window.clearTimeout(sendTimer);
    sendTimer = null;
  }
  // If we pinged very recently (e.g. rapid channel surfing), wait briefly so only the final pick goes out
  const gap = Date.now() - lastPingAt;
  if (gap < FLIP_DEBOUNCE_MS) {
    sendTimer = window.setTimeout(() => {
      sendTimer = null;
      void flushPing(true);
    }, FLIP_DEBOUNCE_MS);
  } else {
    void flushPing(true);
  }
}

/** Return to "browse" after leaving a player (short debounce avoids flickering between episodes). */
export function clearLiveActivity(): void {
  if (clearTimer !== null) window.clearTimeout(clearTimer);
  clearTimer = window.setTimeout(() => {
    clearTimer = null;
    setLiveActivity({ kind: 'browse', native: false });
  }, CLEAR_DEBOUNCE_MS);
}

/** Called immediately when the user toggles "Anonymous statistics" in Settings. */
export function onShareStatsChanged(enabled: boolean): void {
  if (!enabled) {
    if (sendTimer !== null) {
      window.clearTimeout(sendTimer);
      sendTimer = null;
    }
    sendOff(false);
    return;
  }
  void flushPing(true);
}

/** Start the lightweight live-presence loop once on app startup. */
export function startLivePresence(): void {
  if (started || isTestMachine()) return;
  started = true;
  window.setTimeout(() => {
    if (document.visibilityState === 'visible' || current.native) {
      void flushPing(false);
    }
    scheduleHeartbeat();
  }, 10_000);

  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') {
      if (Date.now() - lastPingAt > 90_000) void flushPing(true);
    }
  });
  window.addEventListener('pagehide', () => {
    if (!current.native) sendOff(true);
  });
}
