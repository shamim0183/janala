import { describe, expect, it } from 'vitest';
import { search, type Title } from '../src';

function title(key: string, name: string, type: 'movie' | 'series', year: number, categories: string[] = ['English']): Title {
  return {
    key,
    title: name,
    type,
    year,
    tags: [],
    categories,
    posterCandidates: [],
    hits: 0,
    sources: [{ serverId: 's1', ref: key, title: name, type, categories }],
  };
}

describe('search season & sequel ranking (#220)', () => {
  const catalog: Title[] = [
    title('signal-kr', 'Signal', 'series', 2016, ['Korean']),
    title('signal-movie', 'The Signal', 'movie', 2025, ['English']),
    title('signal-noise', 'Signal Lost in Space', 'movie', 2026, ['English']),
    title('pushpa-1', 'Pushpa', 'movie', 2021, ['South Indian']),
    title('pushpa-2', 'Pushpa 2', 'movie', 2024, ['South Indian']),
    title('link-click', 'Link Click', 'series', 2021, ['Anime']),
    title('click-en', 'Click', 'movie', 2026, ['English']),
  ];

  it('ranks Signal series #1 when searching "Signal season 2" or "Signal S02"', () => {
    expect(search(catalog, 'Signal season 2')[0]?.key).toBe('signal-kr');
    expect(search(catalog, 'Signal S02')[0]?.key).toBe('signal-kr');
  });

  it('finds Signal series strongly for "signal 2" while keeping exact sequel "Pushpa 2" #1', () => {
    expect(search(catalog, 'signal 2')[0]?.key).toBe('signal-kr');
    expect(search(catalog, 'Pushpa 2')[0]?.key).toBe('pushpa-2');
  });

  it('ranks exact title "Link Click" #1 above newer English movies', () => {
    expect(search(catalog, 'Link Click')[0]?.key).toBe('link-click');
  });
});
