/// <reference types="vite/client" />
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import type { Channel } from '../src/types';

vi.mock('../../../apps/web/src/lib/db', () => ({ db: { get: async () => undefined, set: async () => {} } }));
beforeEach(() => {
  vi.resetModules();
  vi.stubGlobal('localStorage', { getItem: () => null, setItem: () => {} });
  vi.useFakeTimers();
});
afterEach(() => vi.useRealTimers());

/** 300 servers of other ISPs that never answer (4 s each) and 60 that do, 10 channels each, as a phone in Bangladesh sees it */
async function check(atOnce: { hosts: number; channels: number }) {
  const h = await import('../../../apps/web/src/lib/channelHealth');
  await h.loadHealth(1);
  const all = Array.from({ length: 360 * 10 }, (_, i) => ({ id: 'c' + i, serverId: 's', name: 'c' + i, url: `http://h${i % 360}/${i}.m3u8` }) as Channel);
  const host = (c: Channel) => +c.url.match(/h(\d+)/)![1];
  const open = new Map<number, number>();
  let most = 0;
  const from = Date.now();
  let done = 0;
  void h
    .runHealth(all, async (c) => {
      const n = (open.get(host(c)) ?? 0) + 1;
      open.set(host(c), n);
      most = Math.max(most, n);
      const dead = host(c) % 6 !== 0;
      await new Promise((r) => setTimeout(r, dead ? 4000 : 300));
      open.set(host(c), open.get(host(c))! - 1);
      return dead ? 'silent' : 300;
    }, atOnce)
    .then(() => (done = Date.now()));
  while (!done) await vi.advanceTimersByTimeAsync(500);
  expect(all.filter(h.playsHere).length).toBe(600);
  expect(most).toBeLessThanOrEqual(8);
  return (done - from) / 1000;
}

it('a phone checks 3,600 channels in about a minute, and never asks one server more than 8 things at once', async () => {
  const s = await check({ hosts: 40, channels: 24 });
  console.info(`40 / 24 at once: ${Math.round(s)} s`);
  expect(s).toBeLessThan(90);
});

it('older apps and TVs: dead servers are ruled out in half the time', async () => {
  const s = await check({ hosts: 8, channels: 8 });
  console.info(`8 / 8 at once: ${Math.round(s)} s`);
  expect(s).toBeLessThan(260);
});
