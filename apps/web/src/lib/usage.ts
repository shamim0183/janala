/**
 * Anonymous usage, counted on this device: how often the app is opened, minutes used and in
 * which hours (Bangladesh time). Nothing about what is watched. Finished days ride along with the
 * once-a-day hello (lib/directory.ts sayHello) — no extra requests. Off with Settings → Anonymous statistics.
 */
import { platform, isTV } from './platform';

export interface UsageDay {
  day: string;
  opens: number;
  minutes: number;
  hours: number[];
}

const KEY = 'janala:usage';
const bdNow = () => new Date(Date.now() + 6 * 3600_000);
export const bdDay = () => bdNow().toISOString().slice(0, 10);

function load(): Record<string, UsageDay> {
  try {
    return JSON.parse(localStorage.getItem(KEY) || '{}');
  } catch {
    return {};
  }
}
function save(m: Record<string, UsageDay>) {
  try {
    localStorage.setItem(KEY, JSON.stringify(m));
  } catch {
    /* storage full / private mode */
  }
}
function bump(f: (d: UsageDay, hour: number) => void, ago = 0) {
  const m = load();
  const at = new Date(bdNow().getTime() - ago * 60_000);
  const k = at.toISOString().slice(0, 10);
  const d = (m[k] ??= { day: k, opens: 0, minutes: 0, hours: Array(24).fill(0) });
  f(d, at.getUTCHours());
  save(m);
}

export const trackOpen = () => bump((d) => d.opens++);

/** the last [n] minutes, each in the hour (and day) it was really used */
function trackMinutes(n: number) {
  for (let left = Math.min(n, 1440), ago = 0; left > 0; ) {
    // whole hours go in one write
    const part = Math.min(left, new Date(bdNow().getTime() - ago * 60_000).getUTCMinutes() + 1);
    bump((d, h) => {
      d.minutes += part;
      d.hours[h] = (d.hours[h] ?? 0) + part;
    }, ago);
    left -= part;
    ago += part;
  }
}

/** Android's own player (films and Live TV) covers the page: that time counts too */
let native = 0;
let ticks = 0;
/** call when the native player opens; call what it returns when it closes */
export function nativeTime(): () => void {
  const t0 = Date.now();
  const c0 = ticks;
  native++;
  return () => {
    native--;
    // Android may have slowed the page's clock behind the player: add what it missed
    trackMinutes(Math.round((Date.now() - t0) / 60_000) - (ticks - c0));
  };
}

let clock: ReturnType<typeof setInterval> | null = null;
/** counts the minutes the app is on screen, minute by minute, so nothing is lost when the app is closed from the player */
export function startUsageClock() {
  trackOpen();
  if (clock) return;
  clock = setInterval(() => {
    if (native) ticks++;
    if (native || document.visibilityState === 'visible') trackMinutes(1);
  }, 60_000);
  // a phone app coming back from the background counts as another open
  let hiddenAt = 0;
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'hidden') hiddenAt = native ? 0 : Date.now();
    else if (hiddenAt && Date.now() - hiddenAt > 30 * 60_000) trackOpen();
  });
}

/** finished days not reported yet (today stays here until tomorrow) */
export function pendingUsage(): UsageDay[] {
  const today = bdDay();
  return Object.values(load())
    .filter((d) => d.day < today)
    .sort((a, b) => a.day.localeCompare(b.day))
    .slice(-7);
}

/**
 * May this device's anonymous statistics go out today? On unless switched off in Settings. Without a choice they
 * start the day after this version first ran, so "What's new" and the switch come before anything is sent.
 */
export const statsOn = (choice: boolean | undefined, from: string, today: string) => choice ?? (!!from && today > from);

export function clearUsage(days: string[]) {
  const m = load();
  for (const d of days) delete m[d];
  // never keep more than two weeks if reports keep failing
  const keep = Object.keys(m).sort().slice(-14);
  save(Object.fromEntries(keep.map((k) => [k, m[k]])));
}

export function usagePlatform(): string {
  const p = platform();
  if (p === 'android') return isTV() ? 'android-tv' : 'android';
  if (p === 'hub') return 'pc';
  return p;
}

/** The device's model for the admin device list ("Redmi Note 8 Pro", "Samsung TV UA43T5300"); no ids. */
export function deviceModel(): string {
  try {
    const ua = navigator.userAgent;
    const p = platform();
    if (p === 'tizen') {
      const w = (window as any).webapis?.productinfo;
      let m = '';
      try {
        m = String(w?.getRealModel?.() || w?.getModel?.() || '');
      } catch {
        /* no productinfo */
      }
      const v = /Tizen (\d+(?:\.\d+)?)/.exec(ua)?.[1];
      return `Samsung TV ${m}`.trim() + (v ? ` (Tizen ${v})` : '');
    }
    if (p === 'webos') {
      let model = '';
      let sdk = '';
      try {
        const raw = (window as any).PalmSystem?.deviceInfo;
        const info = typeof raw === 'string' ? JSON.parse(raw) : raw;
        if (info?.modelName) model = String(info.modelName);
        if (info?.sdkVersion) sdk = String(info.sdkVersion);
      } catch {
        /* no PalmSystem.deviceInfo */
      }
      const v = /Chrome\/(\d+)/.exec(ua)?.[1];
      const tag = [sdk ? `webOS ${sdk}` : '', v ? `Chrome ${v}` : ''].filter(Boolean).join(' • ');
      return `LG TV ${model}`.trim() + (tag ? ` (${tag})` : '');
    }
    if (/iPhone|iPad/.test(ua)) {
      const ios = /OS (\d+)_/.exec(ua)?.[1];
      const dev = /iPad/.test(ua) ? 'iPad' : 'iPhone';
      return ios ? `${dev} (iOS ${ios})` : dev;
    }
    if (p === 'android' || /Android/.test(ua)) {
      // "Linux; Android 13; SM-A525F Build/TP1A...; wv)" → "SM-A525F (Android 13)"
      const m = /Android ([\d.]+)([^)]*)\)/.exec(ua);
      const model = (m?.[2] ?? '')
        .split(';')
        .map((x) => x.replace(/\s*Build\/.*$/, '').trim())
        .find((x) => x && !/^(wv|K|U|[a-z]{2}[-_][A-Za-z]{2})$/.test(x)) ?? '';
      const v = m?.[1] ? `Android ${m[1].split('.')[0]}` : 'Android';
      return model ? `${model} (${v})` : v;
    }
    if (/Windows/.test(ua)) return 'Windows PC';
    if (/Mac OS X/.test(ua)) return 'Mac';
    if (/Linux/.test(ua)) return 'Linux PC';
    return '';
  } catch {
    return '';
  }
}

/** our own tests (a driven browser, Android's emulator): never counted as a viewer */
export const isTestMachine = () => navigator.webdriver === true || /sdk_gphone|SDK built for|Emulator|AOSP ATD/i.test(navigator.userAgent);
