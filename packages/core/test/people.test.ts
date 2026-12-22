import { describe, expect, it } from 'vitest';
import { confirmPerson, isCamItem, isCamName, isPerson, mergePeople, peopleInCatalog, respell, withoutCam, worksInCatalog, worksToCheck, type Title } from '../src/index';

const T = (title: string, year?: number, meta?: object, type = 'movie') => ({ key: `${title}|${year}`, title, year, type, posterCandidates: [], categories: [], tags: [], hits: 0, sources: [], meta }) as unknown as Title;
const names = (l: Title[]) => l.map((t) => t.title);

describe('search by actor / director (#148)', () => {
  it('knows a person by full name, part of it, Bangla or another spelling', () => {
    for (const q of ['Shah Rukh Khan', 'shah rukh', 'Shahrukh Khan', 'শাহরুখ খান']) expect(isPerson(q, 'Shah Rukh Khan'), q).toBe(true);
    for (const q of ['Salman Khan', 'sha', 'avatar', 'an']) expect(isPerson(q, 'Shah Rukh Khan'), q).toBe(false);
  });
  const cat = [
    T('Jawan', 2023, { cast: ['Shah Rukh Khan', 'Nayanthara'], director: ['Atlee'] }),
    T('Pathaan', 2023),
    T('Don', 2006),
    T('Don', 1978),
    T('Inception', 2010, { imdbId: 'tt1375666', director: ['Christopher Nolan'] }),
    T('Khan Brothers', 2001),
  ];
  it('finds titles by known cast and director', () => {
    expect(names(peopleInCatalog(cat, 'shahrukh khan').titles)).toEqual(['Jawan']);
    expect(peopleInCatalog(cat, 'nolan')).toMatchObject({ name: 'Christopher Nolan', titles: [{ title: 'Inception' }] });
  });
  it('matches a filmography by name + year or IMDb id, never another film of the same name', () => {
    const got = worksInCatalog(cat, [{ title: 'Pathaan', year: 2023 }, { title: 'Don', year: 2006 }, { title: 'X', imdbId: 'tt1375666' }]);
    expect(got.map((t) => `${t.title} ${t.year}`)).toEqual(['Pathaan 2023', 'Don 2006', 'Inception 2010']);
  });
  it('is sure it is a person before showing an online filmography', () => {
    expect(confirmPerson('shahrukh khan', [['Shah Rukh Khan', 'Atlee'], ['Shah Rukh Khan'], ['Kajol'], ['Shah Rukh Khan']])).toBe('Shah Rukh Khan');
    expect(confirmPerson('khan', [['William Shatner'], ['Marlon Brando'], ['Aamir Khan'], ['Tom Hanks']])).toBe(null);
    expect(confirmPerson('avatar', [])).toBe(null);
    expect(worksToCheck('khan', [{ title: 'My Name Is Khan', imdbId: 'a' }, { title: 'Jawan', imdbId: 'b' }]).map((w) => w.title)).toEqual(['Jawan']);
  });
  it('learns the usual spelling from the titles that came back', () => {
    expect(respell('shahrukh khan', [{ title: 'Kuch' }, { title: 'Up Close and Personal with Shah Rukh Khan' }])).toBe('shah rukh khan');
    expect(respell('home alone', [{ title: 'Home Alone' }])).toBe(null);
  });
  it('keeps titles named like the query on top, then the person, no repeats', () => {
    expect(names(mergePeople('khan', [cat[0], cat[5]], [cat[1], cat[0]]))).toEqual(['Khan Brothers', 'Pathaan', 'Jawan']);
  });
});

describe('hide CAM prints (#148)', () => {
  it('knows CAM names, not films called Cam or Camp', () => {
    for (const n of ['Movie.2026.1080p.HDCAM.x264.mkv', 'Movie 2026 HQ-CAM', 'Movie_2026_HDTS_', 'A 720p Hindi CAM', 'x%5BHDCAM%5D.mkv', 'Movie HDTC', 'Movie CAMRip']) expect(isCamName(n), n).toBe(true);
    for (const n of ['Cam (2018) 1080p WEB-DL.mkv', 'Camp Rock 720p', 'Scam 1992 1080p', 'Movie 1080p BluRay', 'Campus 100%.mkv', 'Movie DTS-HD 1080p']) expect(isCamName(n), n).toBe(false);
  });
  it('drops only the CAM copies', () => {
    expect(isCamItem({ title: 'X', ref: '/Movies/X 2026 HDCAM/' })).toBe(true);
    expect(isCamItem({ title: 'X', ref: '/x/', tags: ['CAM'] })).toBe(true);
    expect(withoutCam([{ url: 'http://a/X.HDCAM.mkv' }, { url: 'http://a/X.1080p.mkv' }])).toHaveLength(1);
  });
});
