/**
 * Downloads on an Android phone: Android's own download service saves the file (DownloadsPlugin, app 0.43), so it goes on when
 * Janala is closed. The list itself (title, poster) is kept here; what Android tells about each file is added when asked.
 */
import { registerPlugin } from '@capacitor/core';
import type { HubDownloadItem } from './hubDownloads';

/** what the phone's service says about one download */
export interface PhoneFile {
  id: string;
  /** waiting: for the internet, or for Wi-Fi */
  status: 'queued' | 'downloading' | 'waiting' | 'completed' | 'failed';
  reason: number;
  got: number;
  total: number;
  uri?: string;
}
interface DownloadsPlugin {
  start(o: { url: string; title: string }): Promise<{ id: string }>;
  list(o: { ids: string[] }): Promise<{ items: PhoneFile[] }>;
  remove(o: { id: string }): Promise<void>;
}
const Downloads = registerPlugin<DownloadsPlugin>('Downloads');

export type Saved = Pick<HubDownloadItem, 'id' | 'titleKey' | 'title' | 'subtitle' | 'poster' | 'url' | 'createdAt'>;
const KEY = 'janala:phone-downloads';

function saved(): Saved[] {
  try {
    const l = JSON.parse(localStorage.getItem(KEY) || '[]') as Saved[];
    return Array.isArray(l) ? l.filter((x) => x && typeof x.id === 'string' && typeof x.url === 'string') : [];
  } catch {
    return [];
  }
}
function save(l: Saved[]) {
  try {
    localStorage.setItem(KEY, JSON.stringify(l));
  } catch {
    /* full */
  }
}

/** Android's numbers for why a download stopped (DownloadManager.ERROR_*), or the server's HTTP answer */
export function whyFailed(reason: number, bn: boolean): string {
  if (reason === 1006) return bn ? 'ফোনে জায়গা নেই' : 'No space left on the phone';
  if (reason === 1007) return bn ? 'স্টোরেজ পাওয়া যায়নি' : 'Storage not found';
  if (reason === 1008 || reason === 1004) return bn ? 'সংযোগ কেটে গেছে' : 'The connection was cut';
  if (reason >= 400 && reason < 600) return bn ? `সার্ভার ফাইলটা দেয়নি (${reason})` : `The server refused the file (${reason})`;
  return bn ? 'ডাউনলোড হয়নি' : 'The download stopped';
}

let last = new Map<string, { got: number; at: number; bps: number }>();

/** the saved list with what Android says now; a file deleted elsewhere (file manager's Downloads) is left out */
export function withState(list: Saved[], files: PhoneFile[], now: number, bn: boolean): HubDownloadItem[] {
  const by = new Map(files.map((f) => [f.id, f]));
  const seen = new Map<string, { got: number; at: number; bps: number }>();
  const out: HubDownloadItem[] = [];
  for (const s of list) {
    const f = by.get(s.id);
    if (!f) continue;
    const was = last.get(s.id);
    const got = Math.max(0, f.got);
    const now1 = was && now - was.at < 300 ? was : { got, at: now, bps: was ? Math.max(0, Math.round(((got - was.got) * 1000) / (now - was.at))) : 0 };
    if (f.status === 'downloading') seen.set(s.id, now1);
    out.push({
      ...s,
      filePath: f.uri ?? '',
      status: f.status === 'waiting' ? 'queued' : f.status,
      waiting: f.status === 'waiting',
      receivedBytes: got,
      totalBytes: Math.max(0, f.total), // -1 = the server didn't say
      speedBps: f.status === 'downloading' ? now1.bps : 0,
      error: f.status === 'failed' ? whyFailed(f.reason, bn) : undefined,
    });
  }
  last = seen;
  return out;
}

/** throws on apps before 0.43, which have no such plugin */
export async function phoneList(bn: boolean): Promise<HubDownloadItem[]> {
  const l = saved();
  const { items } = await Downloads.list({ ids: l.map((x) => x.id) });
  const out = withState(l, items, Date.now(), bn);
  const gone = new Set(l.filter((x) => !out.some((y) => y.id === x.id)).map((x) => x.id));
  if (gone.size) save(saved().filter((x) => !gone.has(x.id))); // read again: one may have started meanwhile
  return out;
}

export async function phoneStart(o: { url: string; title: string; titleKey: string; subtitle?: string; poster?: string }) {
  const { id } = await Downloads.start({ url: o.url, title: [o.title, o.subtitle].filter(Boolean).join(' ') });
  save([{ id, url: o.url, title: o.title, titleKey: o.titleKey, subtitle: o.subtitle ?? '', poster: o.poster, createdAt: Date.now() }, ...saved()]);
}

export async function phoneRemove(id: string) {
  await Downloads.remove({ id });
  save(saved().filter((x) => x.id !== id));
}

/** a failed one again, from the start */
export async function phoneRetry(id: string) {
  const s = saved().find((x) => x.id === id);
  if (!s) return;
  await phoneRemove(id).catch(() => {});
  await phoneStart(s);
}
