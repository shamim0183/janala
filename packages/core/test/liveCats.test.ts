import { describe, expect, it } from 'vitest';
import { abroadTag, currentHidden, isLiveHidden, liveInfo, liveInfoOfCopies } from '../../../apps/web/src/features/live_tv/domain/liveCats';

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
  ['Bangla', 'Jalsha Movies', '', 'India Bangla, Bangla Movies'],
  ['Kolkata', 'Some Channel', '', 'India Bangla'],
  // names as in the public playlists
  ['News', 'Tara TV (720p)', 'TaraTV.in@SD', 'India Bangla, Bangla News'],
  ['Undefined', 'R Plus (576p)', 'RPlus.in@SD', 'India Bangla, Bangla News'],
  ['Animation;Kids', 'ZB Cartoon (1080p)', 'ZBCartoon.in', 'India Bangla, Kids'],
  ['Culture', 'Channel S (United Kingdom) (1080p)', 'ChannelS.uk', 'Bangladesh'],
  ['Entertainment', 'Friends TV', '', 'Entertainment'],
  ['Business', 'ET Now', 'ETNow.in', 'News'],
  // a well-known name counts more than a wrong label
  ['Movies', 'Travelxp HD', '', 'Documentary'],
  ['Hindi', 'Travelxp 4K', '', 'Documentary'],
  ['Hindi', 'Travelxp Bangla', '', 'India Bangla, Documentary'],
  ['Hindi Movies', 'Star Plus HD', '', 'Hindi / India'],
  ['Entertainment', 'Star Sports 1 Hindi', '', 'Sports'],
  ['Movies', 'Discovery Bangla', '', 'India Bangla, Documentary'],
  ['News', 'Nick Jr', '', 'Kids'],
  ['Kids', 'Zee Cinema', '', 'Hindi Movies'],
  // religious is not Islamic by itself; Indian channels go to Hindi / India
  ['Religious', 'Aastha HD (1080p)', 'Aastha.in@HD', 'Religious'],
  ['Religious', 'ZB Bhakti', 'ZBBhakti.in', 'India Bangla, Religious'],
  ['Religious', 'Madani Channel Bangla (720p)', 'MadaniChannelBangla.bd', 'Bangladesh, Islamic'],
  ['Religious', 'Peace TV Urdu', '', 'Islamic'],
  ['Entertainment', 'Zee Marathi HD (1080p)', 'ZeeMarathi.in@HD', 'Hindi / India'],
  ['Entertainment', 'Show Channel', '', 'Entertainment'],
  // same short names abroad
  ['Bangla', 'RTV (Austria) (1080p)', '', 'Other'],
  ['Bangla', 'NTV (Turkiye)', '', 'Other'],
  ['Bangla', 'RTV Noord (1080p)', '', 'Other'],
  ['News', 'NTV (1080p)', 'NTV.tr@SD', 'News'],
  ['News', 'News 24 (1080p)', 'News24.in', 'News'],
  // the name decides where the label says little
  ['Undefined', 'Star Sports 1 HD', '', 'Sports'],
  ['Hindi', 'Sony Max HD', '', 'Hindi Movies'],
  ['English', 'Cartoon Network', '', 'Kids, English'],
  ['English', 'Discovery Kids', '', 'Kids, English'],
  ['', 'National Geographic', '', 'Documentary, English'],
  ['', 'Star Plus HD', '', 'Hindi / India'],
  ['General', 'Saudi Quran', '', 'Islamic'],
  ['', '9XM', '', 'Music'],
  ['', 'BBC World News', '', 'News, English'],
  ['Movies', 'Cartoon Classics', '', 'Entertainment'],
  ['', 'Something', '', 'Other'],
  // "Bangla" on a playlist is the language: Kolkata's channels under it are not in Bangladesh
  ['Bangla', 'Bangla Jago (720p)', '', 'India Bangla, Bangla News'],
  ['Bangla', '38.Enter 10 Bangla', '', 'India Bangla'],
  ['Bangla', 'Orange Bangla TV', '', 'India Bangla'],
  ['Bangla', 'Friends TV', '', 'India Bangla'],
  ['Bangla', 'Rupasi Bangla', '', 'India Bangla'],
  ['BANGLADESH', 'Rupashi Bangla TV', '', 'Bangladesh'],
  ['Indian_Bangla', 'Rongeen Tv', '', 'India Bangla'],
  // nor is anything else a playlist puts under it
  ['Bangladesh', 'Ver Phineas y Ferb', '', 'Other'],
  ['Bangla', 'Tom and Jerry', '', 'Kids'],
  ['Bangla (fast)', 'NTV (Maldives) (x)', '', 'Other'],
  // a playlist's numbers and stamps in front of the name
  ['Bangla', '04.ATN Bangla', '', 'Bangladesh'],
  ['', '13.Channel I', '', 'Bangladesh'],
  ['Bangla', '23.71 TV', '', 'Bangladesh, Bangla News'],
  ['Bangla', 'আয়না টিভি', '', 'Bangladesh'],
  // movies by language; another language, or none known, is Entertainment
  ['Movies', '41.Jalsha Movies HD', '', 'India Bangla, Bangla Movies'],
  ['BANGLADESH', 'Movie Bangla', '', 'Bangladesh, Bangla Movies'],
  ['Bangla', 'SNB Cinema', '', 'Bangla Movies'],
  ['Movies', 'Goldmines', '', 'Hindi Movies'],
  ['Hindi', '50.& Pictures SD', '', 'Hindi Movies'],
  ['HINDI MOVIE', 'Some Channel', '', 'Hindi Movies'],
  ['Movies', 'Star Gold 2 HD', '', 'Hindi Movies'],
  ['Hindi', 'Sony Pix HD', '', 'English Movies, English'],
  ['Movies', 'B4U Bhojpuri Plus', '', 'Entertainment'],
  ['Movies', 'Cine Terror', '', 'Entertainment'],
  ['Movies', 'HBO (Romania)', '', 'Entertainment'],
  // English: what is in English, in its own kind too
  ['English', 'Star Movies Select HD', '', 'English Movies, English'],
  ['ENGLISH MOVIES', 'EN | HBO Movies', '', 'English Movies, English'],
  ['English', '75.Zee Cafe HD', '', 'English'],
  ['Hindi', 'Colors Infinity', '', 'English'],
  ['News', 'CNN', '', 'News, English'],
  ['News', 'CNN Turk', '', 'News'],
  ['News', 'CNBC Awaaz', '', 'News'],
  ['Documentary', 'Discovery Hindi', '', 'Documentary'],
  ['News', 'BBC News', 'BBCNews.uk@SD', 'News, English'],
  ['Entertainment', 'TV Punjab', 'TVPunjab.ca@SD', 'Entertainment'],
];

describe('Live TV categories', () => {
  it.each(CASES)('%s / %s / %s → %s', (category, name, id, cats) => {
    expect(liveInfo({ category, name, id: id || name }).cats.join(', ')).toBe(cats);
  });
  it('the copy that says the most speaks for all copies', () => {
    const c = (category: string, name: string) => ({ category, name, id: name });
    expect(liveInfoOfCopies([c('', 'Xyz'), c('Documentary', 'Xyz HD')]).cats).toEqual(['Documentary']);
    expect(liveInfoOfCopies([c('Entertainment', 'Xyz'), c('English', 'Xyz HD')]).cats).toEqual(['English']);
    // an id that names the country is surer than a label
    expect(liveInfoOfCopies([c('Bangladesh', 'Xyz Bangla'), { category: 'News', name: 'Xyz Bangla', id: 'XyzBangla.in@SD' }]).region).toBe(1);
    expect(liveInfoOfCopies([c('Kids', 'Xyz'), c('Bangla', 'ATN Bangla')]).cats[0]).toBe('Bangladesh');
  });
  it('hidden categories: old "Bangla" covers both, a channel goes when all its categories are hidden', () => {
    expect(currentHidden(['Bangla', 'Kids'])).toEqual(['Bangladesh', 'India Bangla', 'Kids']);
    expect(currentHidden(['Movies'])).toEqual(['Bangla Movies', 'Hindi Movies', 'English Movies']);
    expect(isLiveHidden(['Bangladesh', 'Sports'], new Set(['Bangladesh']))).toBe(false);
    expect(isLiveHidden(['Bangladesh', 'Sports'], new Set(['Bangladesh', 'Sports']))).toBe(true);
  });
});

describe('same name abroad', () => {
  it('NTV of Turkiye is its own channel, not a copy of the Bangla NTV', () => {
    expect(abroadTag({ category: 'Bangla', name: 'NTV (Turkiye)' })).toBe('~turkiye');
    expect(abroadTag({ category: 'News', name: 'NTV (1080p)', id: 'NTV.tr@SD' })).toBe('~tr');
    expect(abroadTag({ category: 'Bangla', name: 'NTV HD' })).toBe('');
    expect(abroadTag({ category: 'Sports', name: 'Star Sports 1 HD' })).toBe('');
  });
});
