/** Client for the free community directory (Cloudflare Worker). Everything here is best-effort. */
import type { Meta, ServerEntry, ServerKind } from '@bdixflix/core';
import { stripSecrets } from '@bdixflix/core';
import { settings } from './settings';

export interface DirServer {
  id: string;
  url: string;
  kind: ServerKind;
  name: string;
  roots?: string[];
  verified: boolean;
  reach: { asn: number; isp: string; ok: number; fail: number }[];
}

const base = () => settings.get().directoryUrl.replace(/\/+$/, '');

async function call<T>(path: string, init?: RequestInit, timeout = 8000): Promise<T | null> {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), timeout);
  try {
    const r = await fetch(base() + path, { ...init, signal: ctrl.signal });
    if (!r.ok) return null;
    return (await r.json()) as T;
  } catch {
    return null;
  } finally {
    clearTimeout(t);
  }
}

const post = (body: unknown): RequestInit => ({ method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

export const directory = {
  whoami: () => call<{ asn: number; isp: string; city?: string }>('/v1/whoami'),
  servers: async () => (await call<{ servers: DirServer[] }>('/v1/servers'))?.servers ?? [],
  /** Share a server. Secrets are stripped here AND again on the server. */
  submit(s: ServerEntry) {
    if (!settings.get().shareServers || s.kind === 'portal') return Promise.resolve(null);
    return call('/v1/servers', post({ url: stripSecrets(s.url), kind: s.kind, name: s.name, roots: s.roots }));
  },
  reach: (results: { id: string; ok: boolean; kind?: string }[]) => (results.length ? call('/v1/reach', post({ results })) : Promise.resolve(null)),
  report: (id: string, reason: string) => call('/v1/report', post({ id, reason })),
  meta: (q: string, year: number | undefined, type: string) =>
    call<Meta | null>(`/v1/meta?q=${encodeURIComponent(q)}&y=${year ?? ''}&t=${type}`, undefined, 10000),
  trending: async () => (await call<{ items: (Meta & { type: string })[] }>('/v1/trending'))?.items ?? [],
  newPair: () => call<{ code: string }>('/v1/pair', { method: 'POST' }),
  pollPair: (code: string) => call<{ url: string | null }>('/v1/pair/' + code),
  pairUrl: (code: string) => `${base()}/pair/${code}`,
};
