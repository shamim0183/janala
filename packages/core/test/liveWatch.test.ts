/// <reference types="vite/client" />
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import type { Channel } from '../src/types';
import { videoAnswers } from '../../../apps/web/src/lib/channelVideo';

vi.mock('../../../apps/web/src/lib/db', () => ({ db: { get: async () => undefined, set: async () => {} } }));
beforeEach(() => {
  vi.resetModules();
  vi.stubGlobal('localStorage', { getItem: () => null, setItem: () => {} });
  vi.useFakeTimers();
});
afterEach(() => vi.useRealTimers());
const load = async () => {
  const h = await import('../../../apps/web/src/lib/channelHealth');
  await h.loadHealth(1);
  return h;
};
const list = (n: number) => Array.from({ length: n }, (_, i) => ({ id: 'c' + i, serverId: 's', name: 'c' + i, url: `http://h${i % 5}/${i}.m3u8` }) as Channel);

it('a channel plays the whole time: the check still ends, one question at a time, after a calm start', async () => {
  const h = await load();
  const all = list(100);
  h.holdHealth();
  let now = 0;
  let most = 0;
  let asked = 0;
  let done = false;
  void h
    .runHealth(all, async () => {
      asked++;
      most = Math.max(most, ++now);
      await new Promise((r) => setTimeout(r, 300));
      now--;
      return 300;
    }, 8)
    .then(() => (done = true));
  await vi.advanceTimersByTimeAsync(14_000);
  expect(asked).toBe(0);
  await vi.advanceTimersByTimeAsync(46_000);
  expect(asked).toBeGreaterThan(30);
  expect(asked).toBeLessThan(60);
  await vi.advanceTimersByTimeAsync(200_000);
  expect(done).toBe(true);
  expect(most).toBe(1);
  expect(all.every(h.playsHere)).toBe(true);
});

it('playing stops: the check goes on at full speed at once', async () => {
  const h = await load();
  const all = list(100);
  const release = h.holdHealth();
  const p = h.runHealth(all, async () => 20, 8);
  await vi.advanceTimersByTimeAsync(5000);
  release();
  await vi.advanceTimersByTimeAsync(100);
  await p;
  expect(all.every(h.playsHere)).toBe(true);
});

it('favourites are checked first, with their video, and the next day again', async () => {
  const h = await load();
  const all = list(50);
  const fav = (c: Channel) => (c.id === 'c33' || c.id === 'c41' ? 0 : 1);
  const asked: [string, boolean | undefined][] = [];
  const probe = async (c: Channel, video?: boolean) => (asked.push([c.id, video]), 20);
  await h.runHealth(all, probe, 1, fav);
  expect(asked.slice(0, 2)).toEqual([['c33', true], ['c41', true]]);
  expect(asked.length).toBe(50);
  asked.length = 0;
  vi.setSystemTime(Date.now() + 864e5 + 1);
  await h.runHealth(all, probe, 1, fav);
  expect(asked.map((x) => x[0])).toEqual(['c33', 'c41']);
});

it('the player got no picture although the playlist answers: dimmed but listed, until it plays or a day later', async () => {
  const h = await load();
  const all = list(10);
  await h.runHealth(all, async () => 20, 8);
  const fail = async (c: Channel, slow: boolean, up = true) => {
    const p = h.copyFailed(c, slow, async () => (up ? 20 : 'silent'), all);
    await vi.advanceTimersByTimeAsync(2000);
    await p;
  };
  await fail(all[0], false, false);
  expect(h.playsHere(all[0])).toBe(true); // the line was down: says nothing about the channel
  await fail(all[0], false);
  await fail(all[1], false);
  await fail(all[2], true);
  expect(h.playsHere(all[0])).toBe(false);
  expect(h.healthyChannels(all).length).toBe(10);
  expect([h.playsHere(all[2]), h.speedHere(all[2])]).toEqual([true, 2]);
  h.channelPlayed(all[0]);
  expect(h.playsHere(all[0])).toBe(true);
  expect(h.playsHere(all[1])).toBe(false);
  vi.setSystemTime(Date.now() + 864e5 + 1);
  expect(h.playsHere(all[1])).toBe(true);
});

it('a playlist without video behind it', async () => {
  const http = (codes: Record<string, number>) => async (r: { url: string; method?: string }) => ({ status: codes[(r.method ?? 'GET') + r.url.slice(8)] ?? 404, url: r.url, headers: {}, text: '#EXTM3U\n#EXTINF:2,\n1.ts\n#EXTINF:2,\n2.ts\n' });
  const media = '#EXTM3U\n#EXTINF:2,\n1.ts\n#EXTINF:2,\n2.ts\n';
  const master = '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow.m3u8\n';
  expect(await videoAnswers(http({ 'HEAD/2.ts': 200 }), 'http://h/a.m3u8', media)).toBe(true);
  expect(await videoAnswers(http({}), 'http://h/a.m3u8', media)).toBe(false);
  expect(await videoAnswers(http({ 'HEAD/2.ts': 403, 'GET/2.ts': 206 }), 'http://h/a.m3u8', media)).toBe(true);
  expect(await videoAnswers(http({ 'GET/low.m3u8': 200, 'HEAD/2.ts': 200 }), 'http://h/a.m3u8', master)).toBe(true);
  expect(await videoAnswers(http({ 'GET/low.m3u8': 200 }), 'http://h/a.m3u8', master)).toBe(false);
  expect(await videoAnswers(async () => Promise.reject(new Error('timeout')), 'http://h/a.m3u8', media)).toBe(true);
});
