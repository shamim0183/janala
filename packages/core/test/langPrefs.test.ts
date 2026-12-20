import { describe, expect, it } from 'vitest';
import { chooseTrack, cleanOrder, moveLang, normLang } from '../src/langPrefs';

describe('normLang', () => {
  it('maps tags, codes and labels to one code', () => {
    expect(normLang('bn')).toBe('ben');
    expect(normLang('ben')).toBe('ben');
    expect(normLang(undefined, 'Bangla [ben]')).toBe('ben');
    expect(normLang('', 'বাংলা')).toBe('ben');
    expect(normLang('en-US')).toBe('eng');
    expect(normLang(null, 'Hindi (AAC 5.1)')).toBe('hin');
    expect(normLang('und', 'Track 2 - english')).toBe('eng');
    expect(normLang('chi')).toBe('zho');
    expect(normLang('fre')).toBe('fra');
    expect(normLang('pt_BR')).toBe('por');
  });
  it('unknown → empty', () => {
    expect(normLang('und')).toBe('');
    expect(normLang(undefined, 'Audio 1')).toBe('');
    expect(normLang(undefined, 'SoundHandler')).toBe('');
    expect(normLang()).toBe('');
  });
  it('does not mistake short words inside labels', () => {
    // "it", "id", "es" inside a label must not turn into Italian / Indonesian / Spanish
    expect(normLang(undefined, 'it is stereo')).toBe('');
    expect(normLang(undefined, 'Director comments')).toBe('');
  });
});

const T = [
  { id: 'a1', lang: 'hin', label: 'Hindi' },
  { id: 'a2', lang: 'eng', label: 'English' },
  { id: 'a3', lang: 'tam', label: 'Tamil' },
];

describe('chooseTrack', () => {
  it('empty order and no block: player keeps its choice', () => {
    expect(chooseTrack(T, [], [], 'a1')).toBeNull();
  });
  it('first wanted language that exists wins', () => {
    expect(chooseTrack(T, ['kor', 'eng', 'hin'], [], 'a1')).toBe('a2');
    expect(chooseTrack(T, ['hin'], [], 'a1')).toBeNull(); // already on it
  });
  it('a blocked current track moves to the first one that is not blocked', () => {
    expect(chooseTrack(T, ['kor'], ['hin'], 'a1')).toBe('a2');
    expect(chooseTrack(T, [], ['hin', 'eng'], 'a1')).toBe('a3');
  });
  it('a blocked language in the order is skipped', () => {
    expect(chooseTrack(T, ['hin', 'tam'], ['hin'], 'a2')).toBe('a3');
  });
  it('everything blocked or nothing picked: leave it', () => {
    expect(chooseTrack(T, [], ['hin', 'eng', 'tam'], 'a1')).toBeNull();
    expect(chooseTrack(T, [], ['hin'], null)).toBeNull();
    expect(chooseTrack([], ['eng'], [], null)).toBeNull();
  });
  it('subtitles off (current null) + a wanted language: turn it on', () => {
    expect(chooseTrack(T, ['eng'], [], null)).toBe('a2');
  });
});

describe('order helpers', () => {
  it('moves up / down within bounds', () => {
    expect(moveLang(['ben', 'eng', 'hin'], 'hin', -1)).toEqual(['ben', 'hin', 'eng']);
    expect(moveLang(['ben', 'eng'], 'ben', -1)).toEqual(['ben', 'eng']);
    expect(moveLang(['ben', 'eng'], 'ben', 1)).toEqual(['eng', 'ben']);
  });
  it('cleans saved values', () => {
    expect(cleanOrder(['eng', 'eng', 'xx', 3, 'hin'], ['hin'])).toEqual(['eng']);
    expect(cleanOrder('eng')).toEqual([]);
  });
});
