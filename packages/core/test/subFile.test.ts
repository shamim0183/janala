import { describe, expect, it } from 'vitest';
import { decodeSubtitle, isSubtitleName, subLabel } from '../src/subFile';

const SRT = '1\n00:00:01,000 --> 00:00:02,000\nআমি বাংলায় গান গাই — café\n';

function utf16(s: string, be: boolean, bom: boolean): Uint8Array {
  const out: number[] = bom ? (be ? [0xfe, 0xff] : [0xff, 0xfe]) : [];
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (be) out.push(c >> 8, c & 255);
    else out.push(c & 255, c >> 8);
  }
  return new Uint8Array(out);
}

describe('subtitle file names', () => {
  it('accepts srt / ass / ssa / vtt in any case', () => {
    for (const n of ['a.srt', 'B.ASS', 'c.d.ssa', 'x.Vtt', ' Movie.2024.bn.srt ']) expect(isSubtitleName(n)).toBe(true);
  });
  it('rejects videos, text files and names without an extension', () => {
    for (const n of ['a.mkv', 'a.txt', 'srt', 'a.srt.zip', '']) expect(isSubtitleName(n)).toBe(false);
  });
  it('strips only the subtitle extension for the label', () => {
    expect(subLabel('Movie.2024.bn.srt')).toBe('Movie.2024.bn');
    expect(subLabel('Show.S01E02.ASS')).toBe('Show.S01E02');
    expect(subLabel('.srt')).toBe('.srt');
  });
});

describe('decodeSubtitle', () => {
  it('reads UTF-8 with and without a BOM', () => {
    const b = new TextEncoder().encode(SRT);
    expect(decodeSubtitle(b)).toBe(SRT);
    expect(decodeSubtitle(new Uint8Array([0xef, 0xbb, 0xbf, ...b]))).toBe(SRT);
  });
  it('reads UTF-16 LE / BE, with or without a BOM', () => {
    expect(decodeSubtitle(utf16(SRT, false, true))).toBe(SRT);
    expect(decodeSubtitle(utf16(SRT, true, true))).toBe(SRT);
    expect(decodeSubtitle(utf16(SRT, false, false))).toBe(SRT);
    expect(decodeSubtitle(utf16(SRT, true, false))).toBe(SRT);
  });
  it('falls back to Windows-1252 for old files that are not UTF-8', () => {
    // "café" with é = 0xE9 (invalid as UTF-8)
    const b = new Uint8Array([...new TextEncoder().encode('1\n00:00:01,000 --> 00:00:02,000\ncaf'), 0xe9, 0x0a]);
    expect(decodeSubtitle(b)).toBe('1\n00:00:01,000 --> 00:00:02,000\ncafé\n');
  });
  it('returns an empty string for an empty file', () => {
    expect(decodeSubtitle(new Uint8Array())).toBe('');
  });
});
