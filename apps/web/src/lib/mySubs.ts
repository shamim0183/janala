/**
 * The viewer's own subtitle file, remembered per video (#91, same as Janala Next's `setUserSub`):
 * loaded once, it comes back by itself the next time that video is opened on this device.
 * Kept in localStorage (not synced): the newest 20 files, each up to 300 KB of text.
 */
const KEY = 'janala:mysubs';
const MAX = 20;
const MAX_TEXT = 300_000;

type Entry = { n: string; t: string; at: number };

function readAll(): Record<string, Entry> {
  try {
    const raw = localStorage.getItem(KEY);
    const o = raw ? (JSON.parse(raw) as Record<string, Entry>) : {};
    return o && typeof o === 'object' ? o : {};
  } catch {
    return {};
  }
}

function newestFirst(all: Record<string, Entry>): string[] {
  return Object.keys(all).sort((a, b) => all[b].at - all[a].at);
}

/** the subtitle the viewer loaded for this video, if any */
export function getMySub(videoKey: string): { name: string; text: string } | null {
  if (!videoKey) return null;
  const e = readAll()[videoKey];
  return e && typeof e.t === 'string' ? { name: e.n, text: e.t } : null;
}

/** remember it for this video; a too-big file is used now but not kept. Never throws. */
export function saveMySub(videoKey: string, name: string, text: string, now = Date.now()): boolean {
  if (!videoKey || text.length > MAX_TEXT) return false;
  const all = readAll();
  all[videoKey] = { n: name, t: text, at: now };
  let keys = newestFirst(all);
  for (const k of keys.slice(MAX)) delete all[k];
  keys = keys.slice(0, MAX);
  // storage full: drop the oldest ones until it fits (the new one stays to the last)
  while (keys.length) {
    try {
      localStorage.setItem(KEY, JSON.stringify(all));
      return true;
    } catch {
      const k = keys.pop()!;
      delete all[k];
    }
  }
  return false;
}

