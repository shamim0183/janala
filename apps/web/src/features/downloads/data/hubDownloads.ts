import { useEffect, useSyncExternalStore } from 'react';
import { platform } from '../../../lib/platform';

export type HubDownloadStatus = 'queued' | 'downloading' | 'paused' | 'completed' | 'failed';

export interface HubDownloadItem {
  id: string;
  titleKey: string;
  title: string;
  subtitle: string;
  poster?: string;
  url: string;
  filePath: string;
  status: HubDownloadStatus;
  receivedBytes: number;
  totalBytes: number;
  speedBps: number;
  error?: string;
  createdAt: number;
}

export interface HubDownloadsState {
  available: boolean;
  checked: boolean;
  dir: string;
  defaultDir: string;
  items: HubDownloadItem[];
}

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

function schedulePoll(active: boolean) {
  if (pollTimer !== null) {
    window.clearTimeout(pollTimer);
    pollTimer = null;
  }
  if (active) {
    pollTimer = window.setTimeout(() => {
      void refreshHubDownloads();
    }, 650);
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
  await fetch('/downloads-api/resume', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ id }),
  }).catch(() => {});
  await refreshHubDownloads();
}

export async function deleteHubDownload(id: string) {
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
    if (!state.checked && platform() === 'hub') {
      void refreshHubDownloads();
    }
  }, []);
  return snap;
}
