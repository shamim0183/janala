/// <reference types="vite/client" />
import { expect, it } from 'vitest';
import { continueTitles, goOnWith, stillInRow } from '../../../apps/web/src/lib/continueRow';

const p = (pos: number, at: number, more?: boolean, dur = 3000) => ({ pos, dur, at, ...(more === undefined ? {} : { more }) });
const row = (x: Parameters<typeof continueTitles>[0]) => [...continueTitles(x).keys()];

it('the title played last comes first', () => {
  expect(row({ 'film|movie': p(500, 10), 'show|1x1': p(500, 30), 'old|movie': p(500, 5) })).toEqual(['show', 'film', 'old']);
});

it('a series stays between two episodes, and goes after its last one', () => {
  expect(row({ 'show|1x1': p(3000, 10, true) })).toEqual(['show']);
  expect(row({ 'show|1x1': p(3000, 10, true), 'show|1x2': p(20, 20, true) })).toEqual(['show']); // the next one opened for a moment
  expect(row({ 'show|1x1': p(3000, 10, true), 'show|1x2': p(3000, 20, false) })).toEqual([]);
  expect(row({ 'film|movie': p(3000, 10) })).toEqual([]);
});

it('a player that never told the length still counts, a moment does not', () => {
  expect(row({ 'film|movie': p(900, 10, undefined, 0), 'other|movie': p(30, 20) })).toEqual(['film']);
});

it('the episode to go on with: the half-watched one, else the next unwatched one, also in the next season', () => {
  const eps = ['1x1', '1x2', '2x1', '2x2'];
  const on = (x: Record<string, ReturnType<typeof p>>) => goOnWith(eps, (e) => x[e]);
  expect(on({})).toBeUndefined();
  expect(on({ '1x1': p(3000, 1), '1x2': p(400, 2) })).toBe('1x2');
  expect(on({ '1x2': p(3000, 2) })).toBe('2x1');
  expect(on({ '1x2': p(3000, 5), '2x1': p(3000, 1) })).toBe('2x2');
  expect(on({ '2x2': p(3000, 5) })).toBeUndefined();
});

it('another device says a series goes on: its last watched episode keeps it here too, an older word does not', () => {
  const of = () => ({ 'show|1x1': p(3000, 10), 'film|movie': p(3000, 10) });
  const a = of();
  expect(stillInRow(a, [{ k: 'show', u: 10 }, { k: 'film', u: 10 }])).toBe(true);
  expect(row(a)).toEqual(['show']);
  expect(stillInRow(a, [{ k: 'show', u: 10 }])).toBe(false); // nothing new
  for (const x of [{ k: 'show', u: 9 }, { k: 'show', u: 10, del: 1 }]) {
    const b = of();
    expect(stillInRow(b, [x])).toBe(false);
    expect(row(b)).toEqual([]);
  }
});
