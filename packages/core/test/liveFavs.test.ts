import { beforeEach, expect, it, vi } from 'vitest';
import type { Channel } from '../src/types';

vi.mock('../../../apps/web/src/lib/db', () => ({ db: { get: async () => undefined, set: async () => {} } }));
const store = new Map<string, string>();
beforeEach(() => {
  store.clear();
  vi.stubGlobal('localStorage', { getItem: (k: string) => store.get(k) ?? null, setItem: (k: string, v: string) => store.set(k, v) });
});
const ch = (name: string, host: string) => ({ id: name, serverId: 's', name, url: `http://${host}/${name}.m3u8` }) as Channel;

it('a favourite stays in the list when the check got no answer; a silent server is asked again the next day', async () => {
  const h = await import('../../../apps/web/src/lib/channelHealth');
  h.LINE.gatherMs = 10;
  await h.loadHealth(1);
  const all = [ch('up', 'a'), ch('btv', 'b'), ch('x', 'b'), ch('y', 'b')];
  let asked = 0;
  const probe = async (c: Channel) => (c.url.includes('//b/') ? (asked++, 'silent' as const) : 50);
  await h.runHealth(all, probe, 2);
  expect(h.healthyChannels(all).map((c) => c.name)).toEqual(['up']);
  expect(h.healthyChannels(all, (c) => c.name === 'btv').map((c) => c.name)).toEqual(['up', 'btv']);
  expect(asked).toBe(2);
  await h.runHealth(all, probe, 2); // same day: not asked again
  expect(asked).toBe(2);
  vi.useFakeTimers({ now: Date.now() + 25 * 3600_000, toFake: ['Date'] });
  await h.runHealth(all, probe, 2);
  vi.useRealTimers();
  expect(asked).toBe(4);
});
