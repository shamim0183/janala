import { useEffect, useSyncExternalStore } from 'react';
import { isAndroid, isTV, platform } from '../../../lib/platform';
import { settings } from '../../../lib/settings';
import { phoneList, phoneRemove, phoneRetry, phoneStart } from './phoneDownloads';

export type HubDownloadStatus = 'queued' | 'downloading' | 'paused' | 'completed' | 'failed';

export interface HubDownloadItem {
  id: string;
  titleKey: string;
  title: string;
  subtitle: string;
  poster?: string;
  url: string;
  /** PC: the path; phone: the finished file's content:// address */
  filePath: string;
  status: HubDownloadStatus;
  receivedBytes: number;
  totalBytes: number;
  speedBps: number;
  error?: string;
  /** phone: held up until the internet is back */
  waiting?: boolean;
  createdAt: number;
}

export interface HubDownloadsState {
  available: boolean;
  checked: boolean;
  dir: string;
  defaultDir: string;
  items: HubDownloadItem[];
}

/** Android phone: the same list and page, but the phone's download service saves the files (no pause, no folder to choose) */
export const onPhone = () => isAndroid() && !isTV();

let state: HubDownloadsState = {
  available: false,
  checked: false,
  dir: '',
  defaultDir: '',
  items: [],
};

const listeners = new Set<() => void>();
let pollTimer: number | null = null;
let inFlight = false;

function emit() {
  listeners.forEach((fn) => fn());
}

function setState(next: Partial<HubDownloadsState>) {
  state = { ...state, ...next };
  emit();
}

export async function refreshHubDownloads(): Promise<boolean> {
  if (onPhone()) return refreshPhone();
  if (platform() !== 'hub') {
    if (!state.checked) setState({ checked: true, available: false });
    return false;
  }
  if (inFlight) return state.available;
  inFlight = true;
  try {
    const r = await fetch('/downloads-api/list', { cache: 'no-store' });
    if (!r.ok) {
      setState({ checked: true, available: false });
      return false;
    }
    const j = (await r.json()) as { dir?: string; defaultDir?: string; items?: HubDownloadItem[] };
    const items = Array.isArray(j.items) ? j.items : [];
    setState({
      checked: true,
      available: true,
      dir: j.dir || '',
      defaultDir: j.defaultDir || '',
      items,
    });
    const hasActive = items.some((x) => x.status === 'downloading' || x.status === 'queued');
    schedulePoll(hasActive);
    return true;
  } catch {
    setState({ checked: true, available: false });
    return false;
  } finally {
    inFlight = false;
  }
}

async function refreshPhone(): Promise<boolean> {
  if (inFlight) return state.available;
  inFlight = true;
  try {
    const items = await phoneList(settings.get().lang === 'bn');
    setState({ checked: true, available: true, items });
    schedulePoll(items.some((x) => x.status === 'downloading' || x.status === 'queued'));
    return true;
  } catch {
    setState({ checked: true, available: false }); // an app before 0.43: the browser downloads
    return false;
  } finally {
    inFlight = false;
  }
}

function schedulePoll(active: boolean) {
  if (pollTimer !== null) {
    window.clearTimeout(pollTimer);
    pollTimer = null;
  }
  if (active) {
    pollTimer = window.setTimeout(() => {
      void refreshHubDownloads();
    }, onPhone() ? 1000 : 650);
  }
}

export async function startHubDownload(payload: {
  url: string;
  title: string;
  titleKey: string;
  subtitle?: string;
  poster?: string;
}): Promise<boolean> {
  try {
    if (onPhone()) {
      await phoneStart(payload);
      await refreshPhone();
      return true;
    }
    const r = await fetch('/downloads-api/start', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    if (!r.ok) return false;
    await refreshHubDownloads();
    return true;
  } catch {
    return false;
  }
}

export async function pauseHubDownload(id: string) {
  await fetch('/downloads-api/pause', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ id }),
  }).catch(() => {});
  await refreshHubDownloads();
}

export async function resumeHubDownload(id: string) {
  if (onPhone()) {
    await phoneRetry(id).catch(() => {});
    await refreshPhone();
    return;
  }
  await fetch('/downloads-api/resume', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ id }),
  }).catch(() => {});
  await refreshHubDownloads();
}

export async function deleteHubDownload(id: string) {
  if (onPhone()) {
    await phoneRemove(id).catch(() => {});
    await refreshPhone();
    return;
  }
  await fetch(`/downloads-api/item/${encodeURIComponent(id)}`, { method: 'DELETE' }).catch(() => {});
  await refreshHubDownloads();
}

export async function pickHubDownloadDir(): Promise<{ dir?: string; cancelled?: boolean; error?: string }> {
  try {
    const r = await fetch('/downloads-api/pick-dir', { method: 'POST' });
    const j = (await r.json()) as { dir?: string; cancelled?: boolean; error?: string };
    await refreshHubDownloads();
    return j;
  } catch (e) {
    return { error: e instanceof Error ? e.message : 'Failed' };
  }
}

export async function setHubDownloadDir(dir: string | null): Promise<{ dir?: string; error?: string }> {
  try {
    const r = await fetch('/downloads-api/set-dir', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ dir }),
    });
    const j = (await r.json()) as { dir?: string; error?: string };
    await refreshHubDownloads();
    return j;
  } catch (e) {
    return { error: e instanceof Error ? e.message : 'Failed' };
  }
}

export async function openHubDownloadDir(id?: string) {
  await fetch('/downloads-api/open-dir', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ id: id || '' }),
  }).catch(() => {});
}

export function hubStreamUrl(id: string): string {
  return `/downloads-api/stream/${encodeURIComponent(id)}`;
}

/** the key the title page keeps this video's place under ("…|2x5", "…|movie") */
export function playKeyOf(d: Pick<HubDownloadItem, 'id' | 'titleKey' | 'subtitle'>): string {
  const ep = /^S(\d+) E(\d+)$/.exec(d.subtitle);
  return d.titleKey ? `${d.titleKey}|${ep ? `${+ep[1]}x${+ep[2]}` : 'movie'}` : d.id;
}

export function itemPercent(d: HubDownloadItem): number {
  if (d.status === 'completed') return 100;
  if (d.totalBytes <= 0) return d.receivedBytes > 0 ? 5 : 0;
  return Math.max(0, Math.min(100, Math.round((d.receivedBytes / d.totalBytes) * 100)));
}

export function useHubDownloads(): HubDownloadsState {
  const snap = useSyncExternalStore(
    (cb) => {
      listeners.add(cb);
      return () => listeners.delete(cb);
    },
    () => state,
  );
  useEffect(() => {
    if (!state.checked && (platform() === 'hub' || onPhone())) {
      void refreshHubDownloads();
    }
  }, []);
  return snap;
}
