/**
 * Anonymous usage, counted on this device: how often the app is opened, minutes used and in
 * which hours (Bangladesh time). Nothing about what is watched. Finished days ride along with the
 * once-a-day hello (lib/directory.ts sayHello) — no extra requests. Off with Settings → share usage.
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
function bump(f: (d: UsageDay, hour: number) => void) {
  const m = load();
  const k = bdDay();
  const d = (m[k] ??= { day: k, opens: 0, minutes: 0, hours: Array(24).fill(0) });
  f(d, bdNow().getUTCHours());
  save(m);
}

export const trackOpen = () => bump((d) => d.opens++);

export function trackMinutes(n: number) {
  if (n <= 0) return;
  bump((d, h) => {
    d.minutes += n;
    d.hours[h] = (d.hours[h] ?? 0) + n;
  });
}

let clock: ReturnType<typeof setInterval> | null = null;
/** counts the minutes the app is on screen (the native player adds its own time, see Player.tsx) */
export function startUsageClock() {
  trackOpen();
  if (clock) return;
  clock = setInterval(() => {
    if (document.visibilityState === 'visible') trackMinutes(1);
  }, 60_000);
  // a phone app coming back from the background counts as another open
  let hiddenAt = 0;
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'hidden') hiddenAt = Date.now();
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
