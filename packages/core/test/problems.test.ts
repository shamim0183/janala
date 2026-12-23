import { describe, expect, it } from 'vitest';
import { cleanProblemText, cleanStack, DeadPress, isNoise, ProblemBook, problemsOn } from '../src/problems';

const book = (o: { day?: string; now?: number; mem?: { v: string | null } } = {}) => {
  const st = { day: o.day ?? '2026-12-24', now: o.now ?? 1000, mem: o.mem ?? { v: null as string | null } };
  return { st, b: new ProblemBook(() => st.mem.v, (v) => (st.mem.v = v), '0.37.0', () => st.day, () => st.now) };
};

describe('problem reports', () => {
  it('never keeps links, IPs, titles, mails or Bangla text', () => {
    const s = cleanProblemText('GET http://172.16.50.4/Movies/Inception.2010.mkv failed for "The Dark Knight" at 10.1.2.3:8080 a@b.com হাওয়া Up.2009.mp4');
    for (const bad of ['172', 'Inception', 'Dark', '10.1', 'a@b', 'হা', 'Up.2009']) expect(s).not.toContain(bad);
    expect(cleanProblemText('SyntaxError: bad\n<html>Secret Movie')).toBe('SyntaxError: bad');
    expect(cleanProblemText("Cannot read properties of undefined (reading 'length')")).toBe('Cannot read properties of undefined (reading length)');
  });
  it('a stack keeps code positions only', () => {
    expect(cleanStack('TypeError: "Secret Movie"\n    at t (https://localhost/assets/index-ab1.js:1:234567)\n at http://10.0.0.1/Movie Name.mkv')).toBe('at t (index-ab1.js:1:234567)');
  });
  it('no internet and cancelled requests are not problems', () => {
    expect(isNoise('Failed to fetch')).toBe(true);
    expect(isNoise('x is not a function')).toBe(false);
    expect(isNoise('Failed to fetch dynamically imported module: x')).toBe(false);
  });
  it('switch: a no to statistics is a no here too, unless switched on by hand', () => {
    expect(problemsOn(undefined, undefined, '2026-12-23', '2026-12-23')).toBe(false);
    expect(problemsOn(undefined, undefined, '2026-12-23', '2026-12-24')).toBe(true);
    expect(problemsOn(undefined, false, '2026-12-23', '2026-12-24')).toBe(false);
    expect(problemsOn(false, true, '2026-12-23', '2026-12-24')).toBe(false);
    expect(problemsOn(true, false, '', '2026-12-24')).toBe(true);
  });
  it('the same problem is one entry a day, and comes back the next day with its count', () => {
    const { b, st } = book();
    b.step('open home');
    for (let i = 0; i < 3; i++) b.add({ kind: 'error', place: 'home', detail: 'x is null ' + i });
    const d = b.due();
    expect(d.length).toBe(1);
    expect(d[0]).toMatchObject({ n: 3, first: true, steps: ['open home'], ver: '0.37.0' });
    b.sending();
    b.sent(d, 1);
    b.add({ kind: 'error', place: 'home', detail: 'x is null 9' });
    st.now += 5 * 3600_000;
    expect(b.due()).toEqual([]); // same day: only counted
    st.day = '2026-12-25';
    b.add({ kind: 'error', place: 'home', detail: 'x is null 4' });
    expect(b.due()[0]).toMatchObject({ n: 2, first: false });
  });
  it('at most two requests a day, and waits when the server is not there', () => {
    const { b, st } = book();
    b.add({ kind: 'crash', place: 'home', detail: 'a' });
    b.sending();
    b.later(24);
    expect(b.due()).toEqual([]);
    st.now += 25 * 3600_000;
    expect(b.due().length).toBe(1);
    b.sending();
    expect(b.due()).toEqual([]);
    st.day = '2026-12-25';
    expect(b.due().length).toBe(1);
  });
  it('survives a restart, a broken save and a flood', () => {
    const mem = { v: null as string | null };
    const one = book({ mem });
    for (let i = 0; i < 50; i++) one.b.add({ kind: 'error', place: 'home', detail: 'e' + 'abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz'.slice(0, i + 1) });
    expect((JSON.parse(mem.v!) as { q: unknown[] }).q.length).toBe(8);
    expect(book({ mem }).b.due().length).toBe(5);
    expect(book({ mem: { v: '{broken' } }).b.due()).toEqual([]);
  });
  it('steps: the last 20, repeats counted', () => {
    const { b } = book();
    for (let i = 0; i < 5; i++) b.step('ok play');
    expect(b.steps).toEqual(['ok play x5']);
    for (let i = 0; i < 40; i++) b.step(i % 2 ? 'open home' : 'open live');
    expect(b.steps.length).toBe(20);
  });
  it('dead button: four quick presses with no reaction', () => {
    const d = new DeadPress();
    const btn = {};
    for (let i = 0; i < 4; i++) d.press(btn, i * 300);
    expect(d.dead()).toBe(true);
    d.reset();
    for (let i = 0; i < 4; i++) d.press(btn, i * 300);
    d.reacted = true;
    expect(d.dead()).toBe(false);
    for (let i = 0; i < 4; i++) d.press(btn, 10_000 + i * 2000); // calm presses
    expect(d.dead()).toBe(false);
  });
});
