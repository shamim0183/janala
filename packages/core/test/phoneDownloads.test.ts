/// <reference types="vite/client" />
import { describe, expect, it } from 'vitest';
import { playKeyOf } from '../../../apps/web/src/features/downloads/data/hubDownloads';
import { whyFailed, withState, type PhoneFile, type Saved } from '../../../apps/web/src/features/downloads/data/phoneDownloads';

const item = (id: string): Saved => ({ id, titleKey: 'm|film', title: 'Film', subtitle: '', url: `http://a/${id}.mkv`, createdAt: 1 });
const file = (id: string, o: Partial<PhoneFile> = {}): PhoneFile => ({ id, status: 'downloading', reason: 0, got: 0, total: 1000, ...o });

describe('downloads on a phone', () => {
  it('counts the speed between two looks and forgets it when the download ends', () => {
    expect(withState([item('1')], [file('1', { got: 100 })], 1000, false)[0].speedBps).toBe(0);
    expect(withState([item('1')], [file('1', { got: 600 })], 2000, false)[0].speedBps).toBe(500);
    const done = withState([item('1')], [file('1', { status: 'completed', got: 1000, uri: 'content://x/1' })], 3000, false)[0];
    expect(done).toMatchObject({ status: 'completed', speedBps: 0, filePath: 'content://x/1' });
  });

  it('leaves out a file deleted outside Janala, and shows one that waits for the internet as still going', () => {
    const l = withState([item('1'), item('2')], [file('2', { status: 'waiting', reason: 2, total: -1 })], 1, false);
    expect(l.map((x) => [x.id, x.status, x.waiting, x.totalBytes])).toEqual([['2', 'queued', true, 0]]);
  });

  it('says why it stopped', () => {
    expect(whyFailed(1006, false)).toMatch(/space/);
    expect(whyFailed(404, false)).toMatch(/404/);
  });

  it('keeps the place under the same key as the title page', () => {
    expect(playKeyOf({ id: 'x', titleKey: 's|show', subtitle: 'S2 E5' })).toBe('s|show|2x5');
    expect(playKeyOf({ id: 'x', titleKey: 'm|film', subtitle: '1080p' })).toBe('m|film|movie');
  });
});
