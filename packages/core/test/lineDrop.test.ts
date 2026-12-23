/// <reference types="vite/client" />
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import type { Channel } from '../src/types';

const saved = new Map<string, unknown>();
vi.mock('../../../apps/web/src/lib/db', () => ({ db: { get: async (k: string) => saved.get(k), set: async (k: string, v: unknown) => void saved.set(k, JSON.parse(JSON.stringify(v))) } }));
const getJson = vi.fn();
vi.mock('../../../apps/web/src/lib/meta', () => ({ CINEMETA: 'x', getJson: (u: string) => getJson(u) }));
beforeEach(() => {
  vi.resetModules();
  saved.clear();
  vi.stubGlobal('localStorage', { getItem: () => null, setItem: () => {} });
  vi.useFakeTimers();
});
afterEach(() => vi.useRealTimers());
const load = () => import('../../../apps/web/src/lib/channelHealth');
const list = (hosts: number, per: number) =>
  Array.from({ length: hosts * per }, (_, i) => ({ id: 'c' + i, serverId: 's', name: 'c' + i, url: `http://h${i % hosts}/${i}.m3u8` }) as Channel);
const finish = async (p: Promise<unknown>) => {
  let done = false;
  void p.then(() => (done = true));
  while (!done) await vi.advanceTimersByTimeAsync(1000);
};

it.each([0, 4000])('the line drops for 30 s during the check (a lost request takes %i ms): no channel is lost', async (lost) => {
  const h = await load();
  await h.loadHealth(1);
  const all = list(40, 25);
  let n = 0;
  let downFrom = Infinity;
  const dead = (c: Channel) => c.url.includes('//h3/');
  await finish(
    h.runHealth(all, async (c) => {
      if (++n === 200) downFrom = Date.now();
      const off = () => Date.now() >= downFrom && Date.now() < downFrom + 30_000;
      if (off() || dead(c)) {
        await new Promise((r) => setTimeout(r, lost));
        return 'silent';
      }
      await new Promise((r) => setTimeout(r, 20));
      return off() ? 'silent' : 20;
    }, 8),
  );
  expect(all.filter((c) => !h.playsHere(c)).every(dead)).toBe(true);
  expect(h.healthyChannels(all).length).toBe(975); // the server that is really dead is still left out
});

it('the line stays away: the check stops, saves nothing wrong, and the next one goes on', async () => {
  const h = await load();
  await h.loadHealth(1);
  const all = list(40, 25);
  let n = 0;
  await finish(h.runHealth(all, async () => (++n <= 200 ? 50 : 'silent'), 8));
  expect(h.healthyChannels(all).length).toBe(1000);
  await finish(h.runHealth(all, async () => 50, 8));
  expect(all.every(h.playsHere)).toBe(true);
});

it('offline from the start: nothing is saved', async () => {
  const h = await load();
  await h.loadHealth(1);
  const all = list(5, 5);
  await finish(h.runHealth(all, async () => 'silent', 8));
  await finish(h.runHealth(all, async () => 50, 8));
  expect(all.every(h.playsHere)).toBe(true);
});

it('channels hidden by mistake before this version come back after the next check; the others stay hidden meanwhile', async () => {
  let h = await load();
  await h.loadHealth(1);
  const all = list(4, 10);
  await finish(h.runHealth(all, async (c) => (/h[01]\//.test(c.url) ? 50 : 'no'), 8));
  (saved.get('chhealth:1') as { rules: number }).rules = 2; // as an older version left it
  vi.resetModules();
  h = await load();
  await h.loadHealth(1);
  expect(h.healthyChannels(all).length).toBe(20);
  await finish(h.runHealth(all, async (c) => (/h3\//.test(c.url) ? 'no' : 50), 8));
  expect(h.healthyChannels(all).length).toBe(30);
});

it('a channel that fails to play is hidden only when the line works', async () => {
  const h = await load();
  await h.loadHealth(1);
  const all = list(3, 3);
  await finish(h.runHealth(all, async () => 50, 8));
  const off = h.channelFailed([all[0]], async () => 'silent', all);
  await finish(off);
  expect(await off).toBe(false);
  expect(h.playsHere(all[0])).toBe(true);
  const dead = h.channelFailed([all[0]], async (c) => (c === all[0] ? 'silent' : 50), all);
  await finish(dead);
  expect(await dead).toBe(true);
  expect(h.playsHere(all[0])).toBe(false);
});

it('actor search asks again after the line was down, and only once when it was answered', async () => {
  const { findPeople } = await import('../../../apps/web/src/lib/people');
  const cat = [{ key: 'k', title: 'Film 1', year: 2020, type: 'movie' }] as never;
  let hits = 0;
  getJson.mockImplementation(async () => null);
  await findPeople(cat, 'shakib khan', () => hits++);
  expect(hits).toBe(0);
  getJson.mockImplementation(async (u: string) =>
    u.includes('/catalog/') ? { metas: [1, 2, 3].map((i) => ({ id: 'tt' + i, name: 'Film ' + i, releaseInfo: '2020' })) } : { meta: { cast: ['Shakib Khan'] } },
  );
  await findPeople(cat, 'shakib khan', () => hits++);
  expect(hits).toBe(1);
  const calls = getJson.mock.calls.length;
  await findPeople(cat, 'shakib khan', () => hits++);
  expect(hits).toBe(2);
  expect(getJson.mock.calls.length).toBe(calls);
});
