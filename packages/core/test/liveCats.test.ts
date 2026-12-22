import { describe, expect, it } from 'vitest';
import { currentHidden, isLiveHidden, liveInfo, liveInfoOfCopies } from '../../../apps/web/src/features/live_tv/domain/liveCats';

// same cases as Janala Next (live_category_test.dart): label, name, playlist id, categories
const CASES: [string, string, string, string][] = [
  // Bangladesh
  ['Bangla', 'Channel i HD', '', 'Bangladesh'],
  ['General', 'BTV (1080p)', 'BTV.bd@SD', 'Bangladesh'],
  ['Bangladeshi', 'Boishakhi TV', '', 'Bangladesh'],
  ['Bangla', 'RTV (720p)', '', 'Bangladesh'],
  ['Entertainment', 'NTV HD', '', 'Bangladesh'],
  ['Bangla', 'ATN Bangla UK', '', 'Bangladesh'],
  ['Undefined', 'Some New Channel (720p)', 'SomeNew.bd', 'Bangladesh'],
  ['Sports', 'T Sports HD', '', 'Bangladesh, Sports'],
  ['Bangla', 'Duronto TV', '', 'Bangladesh, Kids'],
  // Bangla news
  ['News', 'Somoy TV (1080p)', '', 'Bangladesh, Bangla News'],
  ['Bangla', 'Jamuna TV', '', 'Bangladesh, Bangla News'],
  ['Bangla', 'ABP Ananda', '', 'India Bangla, Bangla News'],
  ['', 'Republic Bangla', '', 'India Bangla, Bangla News'],
  // India Bangla
  ['Bangla', 'Star Jalsha HD', '', 'India Bangla'],
  ['Bangla', 'Zee Bangla (1080p)', 'ZeeBangla.in', 'India Bangla'],
  ['Hindi', 'Colors Bangla HD', '', 'India Bangla'],
  ['Bangla', 'Jalsha Movies', '', 'India Bangla, Movies'],
  ['Kolkata', 'Some Channel', '', 'India Bangla'],
  // names as in the public playlists
  ['News', 'Tara TV (720p)', 'TaraTV.in@SD', 'India Bangla, Bangla News'],
  ['Undefined', 'R Plus (576p)', 'RPlus.in@SD', 'India Bangla, Bangla News'],
  ['Animation;Kids', 'ZB Cartoon (1080p)', 'ZBCartoon.in', 'India Bangla, Kids'],
  ['Culture', 'Channel S (United Kingdom) (1080p)', 'ChannelS.uk', 'Bangladesh'],
  ['Entertainment', 'Friends TV', '', 'Entertainment'],
  ['Business', 'ET Now', 'ETNow.in', 'News'],
  // same short names abroad
  ['Bangla', 'RTV (Austria) (1080p)', '', 'Other'],
  ['Bangla', 'NTV (Turkiye)', '', 'Other'],
  ['Bangla', 'RTV Noord (1080p)', '', 'Other'],
  ['News', 'NTV (1080p)', 'NTV.tr@SD', 'News'],
  ['News', 'News 24 (1080p)', 'News24.in', 'News'],
  // the name decides where the label says little
  ['Undefined', 'Star Sports 1 HD', '', 'Sports'],
  ['Hindi', 'Sony Max HD', '', 'Movies'],
  ['English', 'Cartoon Network', '', 'Kids'],
  ['English', 'Discovery Kids', '', 'Kids'],
  ['', 'National Geographic', '', 'Documentary'],
  ['', 'Star Plus HD', '', 'Hindi / India'],
  ['General', 'Saudi Quran', '', 'Islamic'],
  ['', '9XM', '', 'Music'],
  ['', 'BBC World News', '', 'News'],
  ['Movies', 'Cartoon Classics', '', 'Movies'],
  ['', 'Something', '', 'Other'],
];

describe('Live TV categories', () => {
  it.each(CASES)('%s / %s / %s → %s', (category, name, id, cats) => {
    expect(liveInfo({ category, name, id: id || name }).cats.join(', ')).toBe(cats);
  });
  it('the copy that says the most speaks for all copies', () => {
    const c = (category: string, name: string) => ({ category, name, id: name });
    expect(liveInfoOfCopies([c('', 'Xyz'), c('Movies', 'Xyz HD')]).cats).toEqual(['Movies']);
    expect(liveInfoOfCopies([c('Kids', 'Xyz'), c('Bangla', 'Xyz HD')]).cats[0]).toBe('Bangladesh');
  });
  it('hidden categories: old "Bangla" covers both, a channel goes when all its categories are hidden', () => {
    expect(currentHidden(['Bangla', 'Kids'])).toEqual(['Bangladesh', 'India Bangla', 'Kids']);
    expect(isLiveHidden(['Bangladesh', 'Sports'], new Set(['Bangladesh']))).toBe(false);
    expect(isLiveHidden(['Bangladesh', 'Sports'], new Set(['Bangladesh', 'Sports']))).toBe(true);
  });
});
