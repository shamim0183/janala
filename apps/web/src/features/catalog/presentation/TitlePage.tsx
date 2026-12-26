import type { Episode, MediaFile } from '@janala/core';
import { ArrowLeft, Bookmark, BookmarkCheck, Film, Heart, Play, Server, Star, X, Zap } from 'lucide-react';
import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { norm } from '@janala/core';
import { Poster } from './TitleCard';
import { Button, Chip, Empty, F, Spinner, Zone } from '../../../components/ui';
import { ensureMeta, markUnwatched, markWatched, resolveTitle, type SourceOption } from '../../../lib/engine';
import { t, useLang } from '../../../lib/i18n';
import { isTV } from '../../../lib/platform';
import { DownloadButton, EpisodeDownload } from '../../downloads/presentation/DownloadButton';
import { OpenInPlayer } from '../../../components/OpenInPlayer';
import { setPlayback, type Playback } from '../../playback/presentation/PlayerPage';
import { BackdropMotion } from './BackdropMotion';
import { TrailerFrame } from './TrailerFrame';
import { useStore, isWatched, resumeAt, toast, watchedRatio } from '../../../lib/store';
import { continueTitles, goOnWith } from '../../../lib/continueRow';
import { pauseBgMusic, resumeBgMusic } from '../../../lib/bgMusic';
import { toggleList, useList } from '../../../lib/mylist';
import { isFavServer as isFav, settings, toggleFavServer } from '../../../lib/settings';

function fmtSize(b?: number) {
  if (!b) return '';
  return b > 1e9 ? (b / 1073741824).toFixed(1) + ' GB' : Math.round(b / 1048576) + ' MB';
}

/** what a copy offers, read from its file name: cam rip, two languages, subtitles */
/** Watch later + Favourite: kept on this device */
function MyListButton({ k }: { k: string }) {
  const later = useList('later').includes(k);
  const fav = useList('fav').includes(k);
  const bn = useLang() === 'bn';
  return (
    <>
      <Button variant="glass" icon={later ? <BookmarkCheck className="h-5 w-5" /> : <Bookmark className="h-5 w-5" />} onPress={() => toggleList('later', k)}>
        {later ? (bn ? 'পরে দেখব ✓' : 'Watch later ✓') : bn ? 'পরে দেখব' : 'Watch later'}
      </Button>
      <Button variant="glass" icon={<Heart className={`h-5 w-5 ${fav ? 'fill-red-500 text-red-500' : ''}`} />} onPress={() => toggleList('fav', k)}>
        {fav ? (bn ? 'পছন্দের ✓' : 'Favourite ✓') : bn ? 'পছন্দের' : 'Favourite'}
      </Button>
    </>
  );
}

function fileTags(name: string): string[] {
  const n = name.replace(/[._]/g, ' ');
  const out: string[] = [];
  if (/\b(hd-?cam|cam-?rip|camrip|hdts|hdtc|telesync|predvd)\b/i.test(n)) out.push('CAM');
  if (/\b(dual[ -]?audio|multi[ -]?audio)\b/i.test(n) || /\b(hindi|bangla|bengali|tamil|telugu)\b.*\b(english|eng)\b|\b(english|eng)\b.*\b(hindi|bangla|bengali|tamil|telugu)\b/i.test(n)) out.push('Dual Audio');
  if (/\b(e-?subs?|m-?subs?|subbed|with subs?)\b/i.test(n)) out.push('Subtitles');
  return out;
}

const CAM_RE = /\b(hd-?cam|cam-?rip|camrip|hdts|hdtc|telesync|predvd|dvdscr)\b/i;
const QUAL_RE = /\b(2160p|4k|uhd|1080p|720p|576p|480p|360p)\b/i;
const QUAL_SCORE: Record<string, number> = { '2160p': 60, '4k': 60, uhd: 60, '1080p': 50, '720p': 40, '576p': 30, '480p': 20, '360p': 10 };

/** 4K → 1080p → 720p → SD → Unknown → CAM (even "1080p HDCAM" ranks below real prints) */
function fileQualityRank(f: MediaFile): number {
  const text = `${f.name ?? ''} ${f.url ?? ''}`;
  if (CAM_RE.test(text)) return -100;
  const q = (f.quality ?? QUAL_RE.exec(text)?.[1])?.toLowerCase();
  return q && q in QUAL_SCORE ? QUAL_SCORE[q] : 25;
}

function bestOptionRank(o: SourceOption): number {
  const list = o.files.length ? o.files : (o.episodes?.[0]?.files ?? []);
  return list.length ? Math.max(...list.map(fileQualityRank)) : 0;
}

export function TitlePage() {
  const lang = useLang();
  const nav = useNavigate();
  const { key = '' } = useParams();
  const title = useStore((s) => s.catalog.find((x) => x.key === decodeURIComponent(key)));
  const progress = useStore((s) => s.progress);
  const [opts, setOpts] = useState<SourceOption[]>([]);
  const [loading, setLoading] = useState(true);
  const [sel, setSel] = useState(0);
  const favs = useSyncExternalStore(settings.subscribe, () => settings.get().favServers);
  const [season, setSeason] = useState<number | null>(null);
  const [trailerOpen, setTrailerOpen] = useState(false);

  useEffect(() => {
    if (!trailerOpen) return;
    pauseBgMusic();
    return () => resumeBgMusic();
  }, [trailerOpen]);

  useEffect(() => {
    if (!title) return;
    ensureMeta(title);
    setOpts([]);
    setLoading(true);
    resolveTitle(title, (o) => {
      const sortedOpt: SourceOption = {
        ...o,
        files: [...o.files].sort((a, b) => fileQualityRank(b) - fileQualityRank(a)),
        episodes: o.episodes?.map((e) => ({ ...e, files: [...e.files].sort((a, b) => fileQualityRank(b) - fileQualityRank(a)) })),
      };
      setOpts((p) =>
        [...p, sortedOpt].sort(
          // favourite servers first (#16), then the best quality, then the fastest
          (a, b) => isFav(b.server.id) - isFav(a.server.id) || bestOptionRank(b) - bestOptionRank(a) || (a.server.latencyMs ?? 9e9) - (b.server.latencyMs ?? 9e9),
        ),
      );
    }).finally(() => setLoading(false));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [title?.key]);

  const cur = opts[sel];
  const seasons = useMemo(() => [...new Set(cur?.episodes?.map((e) => e.season) ?? [])], [cur]);

  if (!title) return <Empty icon={<Server className="h-8 w-8" />} title={t('noResults')} />;
  const m = title.meta;

  /** the same episode on every server (other qualities / copies), for the player's Quality menu */
  const epFiles = (ep: Episode) => {
    const tagged = [
      ...ep.files.map((f) => ({ f, lat: cur?.server.latencyMs ?? 9e9, fav: isFav(cur?.server.id) })),
      ...opts.flatMap((o) =>
        (o.episodes?.find((x) => x.season === ep.season && x.episode === ep.episode)?.files ?? []).map((f) => ({
          f,
          lat: o.server.latencyMs ?? 9e9,
          fav: isFav(o.server.id),
        })),
      ),
    ];
    tagged.sort((a, b) => b.fav - a.fav || fileQualityRank(b.f) - fileQualityRank(a.f) || a.lat - b.lat);
    const all = tagged.map((x) => x.f);
    return all.filter((f, i) => all.findIndex((y) => y.url === f.url) === i);
  };
  const toPlayback = (file: MediaFile, label: string, alternatives: MediaFile[], ep?: Episode): Playback => {
    const pkey = `${title.key}|${ep ? `${ep.season}x${ep.episode}` : 'movie'}`;
    const eps = [...(cur?.episodes ?? [])].sort((a, b) => a.season - b.season || a.episode - b.episode);
    const i = ep ? eps.findIndex((e) => e.season === ep.season && e.episode === ep.episode) : -1;
    const nx = i >= 0 ? eps[i + 1] : undefined;
    return {
      file, alternatives, title: m?.title ?? title.title, label, progressKey: pkey, poster: m?.backdrop, imdbId: m?.imdbId, type: title.type, season: ep?.season, episode: ep?.episode,
      next: nx?.files[0] ? () => { const ef = epFiles(nx); return toPlayback(ef[0] ?? nx.files[0], `S${nx.season} E${nx.episode}`, ef.slice(1), nx); } : undefined,
    };
  };
  const play = (file: MediaFile, label: string, alternatives: MediaFile[], ep?: Episode) => {
    setPlayback(toPlayback(file, label, alternatives, ep));
    nav('/play');
  };

  const bestMovie = () => {
    const tagged = opts.flatMap((o) => o.files.map((f) => ({ f, lat: o.server.latencyMs ?? 9e9, fav: isFav(o.server.id) })));
    tagged.sort((a, b) => b.fav - a.fav || fileQualityRank(b.f) - fileQualityRank(a.f) || a.lat - b.lat);
    const all = tagged.map((x) => x.f).filter((f, i, a) => a.findIndex((y) => y.url === f.url) === i);
    if (all.length) play(all[0], title.title, all.slice(1));
  };
  const firstEp = cur?.episodes?.[0];
  // what this device has watched of the series: per season "x of y episodes", and the episode to watch next
  const epProg = (se: number, ep: number) => progress[`${title.key}|${se}x${ep}`];
  const seasonEps = (se: number) => [...new Set((cur?.episodes ?? []).filter((e) => e.season === se).map((e) => e.episode))].sort((a, b) => a - b);
  const seasonStat = (se: number) => {
    const eps = seasonEps(se);
    return { total: eps.length, seen: eps.filter((ep) => isWatched(epProg(se, ep))).length, eps };
  };
  // up next = the first unwatched episode after the last one touched in this season (or the half-watched one)
  const upNext = (se: number): number | undefined => goOnWith(seasonEps(se), (ep) => epProg(se, ep));
  // the big button and the open season go on where the viewer is, not at the first episode
  const inOrder = [...(cur?.episodes ?? [])].sort((a, b) => a.season - b.season || a.episode - b.episode);
  const goOn = goOnWith(inOrder, (e) => epProg(e.season, e.episode));
  const mainEp = goOn ?? firstEp;
  const curSeason = season ?? mainEp?.season ?? 1;
  // marked by hand: a series that isn't in "Continue watching" isn't put there
  const inRow = continueTitles(Object.fromEntries(Object.entries(progress).filter(([k]) => k.startsWith(title.key + '|')))).size > 0;
  const resumeEntry = Object.entries(progress).filter(([k]) => k.startsWith(title.key + '|')).sort((a, b) => b[1].at - a[1].at)[0];

  return (
    <div className="relative min-h-screen pb-16">
      <div className="absolute inset-x-0 top-0 h-[80vh] overflow-hidden [contain:paint]">
        <BackdropMotion title={title} files={opts.flatMap((o) => o.files)} delay={1800} paused={trailerOpen} className={m?.backdrop ? 'opacity-70' : ''} />
        <div className="pointer-events-none absolute inset-0 bg-gradient-to-t from-ink-950 via-ink-950/70 to-ink-950/10" />
        <div className="pointer-events-none absolute inset-0 bg-gradient-to-r from-ink-950/95 via-ink-950/50 to-transparent" />
      </div>

      <Zone className="relative px-4 pt-5 md:px-12 md:pt-10">
        <Button variant="ghost" icon={<ArrowLeft className="h-5 w-5" />} onPress={() => nav(-1)} className="-ml-3 px-3">
          {t('back')}
        </Button>
        {/* poster and text spaced with margins (old Samsung TVs have no flex gap: the text touched the poster) */}
        <div className="mt-6 flex flex-col md:flex-row">
          <Poster title={title} className="mb-6 aspect-[2/3] w-40 shrink-0 animate-cardIn rounded-2xl shadow-2xl ring-1 ring-white/10 md:mb-0 md:mr-10 md:w-64" />
          <div className="min-w-0 max-w-3xl flex-1 animate-fadeUp">
            <h1 className="text-3xl font-black leading-tight md:text-5xl">{m?.title ?? title.title}</h1>
            <div className="mt-3 flex flex-wrap items-center gap-2 text-sm text-white/75">
              {title.year && <span>{title.year}</span>}
              {m?.rating && (
                <span className="inline-flex items-center gap-1.5 rounded-md bg-[#f5c518] px-1.5 py-0.5 text-xs font-black text-black">
                  IMDb <span className="text-sm">{m.rating}</span>
                </span>
              )}
              {m?.runtime && <span>{m.runtime}</span>}
              {title.quality && <span className="rounded border border-white/30 px-1.5">{title.quality}</span>}
              {title.tags.filter((x) => x !== 'HEVC').slice(0, 4).map((g) => (
                <span key={g} className="rounded bg-white/10 px-2 py-0.5 text-xs">
                  {g}
                </span>
              ))}
              {m?.genres?.slice(0, 3).map((g) => (
                <span key={g} className="text-white/55">
                  {g}
                </span>
              ))}
            </div>
            {(m?.overview || cur?.overview) && <p className="mt-4 text-[15px] leading-relaxed text-white/80 md:text-base">{m?.overview || cur?.overview}</p>}
            {(m?.director?.length || m?.cast?.length) && (
              <div className="mt-3 space-y-1 text-sm text-white/60">
                {m?.director?.length ? (
                  <p>
                    <span className="text-white/40">{t('director')}:</span> {m.director.join(', ')}
                  </p>
                ) : null}
                {m?.cast?.length ? (
                  <p className="line-clamp-2">
                    <span className="text-white/40">{t('cast')}:</span> {m.cast.join(', ')}
                  </p>
                ) : null}
              </div>
            )}

            <div className="mt-6 flex flex-wrap gap-3">
              {title.type === 'movie' ? (
                <Button autoFocus disabled={!opts.length} icon={loading && !opts.length ? <Spinner className="h-5 w-5" /> : <Play className="h-5 w-5 fill-current" />} onPress={bestMovie} className="px-8 text-base">
                  {resumeEntry ? t('resume') : t('play')}
                </Button>
              ) : (
                mainEp && (
                  <Button autoFocus icon={<Play className="h-5 w-5 fill-current" />} onPress={() => { const ef = epFiles(mainEp); play(ef[0] ?? mainEp.files[0], goOn ? `S${goOn.season} E${goOn.episode}` : mainEp.title, ef.slice(1), mainEp); }} className="px-8 text-base">
                    {goOn ? t('resume') : t('play')} S{mainEp.season} E{mainEp.episode}
                  </Button>
                )
              )}
              <MyListButton k={title.key} />
              {m?.trailer && (
                <Button variant="glass" icon={<Film className="h-5 w-5" />} onPress={() => setTrailerOpen(true)}>
                  {lang === 'bn' ? 'ট্রেইলার' : 'Trailer'}
                </Button>
              )}
              {!isTV() && (cur?.files[0] || firstEp?.files[0]) && (() => {
                const f = cur?.files[0] ?? firstEp?.files[0];
                if (!f) return null;
                const sub = firstEp && !cur?.files[0] ? `S${firstEp.season} E${firstEp.episode}` : (f.quality || '');
                return (
                  <DownloadButton
                    url={f.url}
                    fileName={f.name || `${title.title}.mp4`}
                    title={title.title}
                    titleKey={title.key}
                    subtitle={sub}
                    poster={title.poster}
                    lang={lang}
                  />
                );
              })()}
              {cur?.files[0] && (
                <OpenInPlayer
                  url={cur.files[0].url}
                  title={title.title}
                  startSec={resumeAt(progress[toPlayback(cur.files[0], title.title, []).progressKey])}
                />
              )}
            </div>

            {/* servers & qualities */}
            <h3 className="mt-9 text-sm font-semibold uppercase tracking-widest text-white/50">{t('chooseServer')}</h3>
            <Zone className="mt-3 flex flex-wrap gap-2">
              {opts.map((o, i) => (
                <F
                  key={o.server.id + i}
                  onPress={() => (setSel(i), setSeason(null))}
                  className={`flex items-center gap-2 rounded-xl border px-3.5 py-2.5 text-left text-sm ${
                    i === sel ? 'border-white bg-white/15' : 'border-white/10 bg-white/5 hover:bg-white/10'
                  } [&.is-focused]:border-white [&.is-focused]:bg-white/20 [&.is-focused]:ring-2 [&.is-focused]:ring-white`}
                >
                  <Zap className={`h-4 w-4 ${(o.server.latencyMs ?? 999) < 150 ? 'text-bd-green' : 'text-amber-400'}`} />
                  <span className="font-semibold">{o.server.name}</span>
                  {favs.indexOf(o.server.id) >= 0 && <Star className="h-3.5 w-3.5 fill-amber-400 text-amber-400" />}
                  <span className="opacity-60">{o.server.latencyMs ?? '?'} ms</span>
                </F>
              ))}
              {loading && <Spinner className="m-2 h-5 w-5" />}
              {/* favourite server (#16): its files come first everywhere from now on */}
              {cur && (
                <F
                  onPress={() => toggleFavServer(cur.server.id)}
                  className="flex items-center gap-2 rounded-xl border border-white/10 px-3.5 py-2.5 text-sm text-white/80 hover:bg-white/10 [&.is-focused]:border-white [&.is-focused]:bg-white/20 [&.is-focused]:ring-2 [&.is-focused]:ring-white"
                >
                  <Star className={`h-4 w-4 ${favs.indexOf(cur.server.id) >= 0 ? 'fill-amber-400 text-amber-400' : ''}`} />
                  {favs.indexOf(cur.server.id) >= 0 ? t('favServerOn') : t('favServerAdd')}
                </F>
              )}
            </Zone>

            {title.type === 'movie' && cur && (
              <Zone className="mt-4 space-y-2">
                {cur.files.map((f) => (
                  <F
                    key={f.url}
                    onPress={() => play(f, title.title, [...cur.files, ...opts.flatMap((o) => o.files)].filter((x, i, a) => x !== f && a.findIndex((y) => y.url === x.url) === i))}
                    className="flex w-full items-center gap-3 rounded-xl bg-white/5 px-4 py-3 text-left hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black"
                  >
                    <Play className="h-4 w-4 shrink-0" />
                    <span className="min-w-0 flex-1 truncate text-sm">{f.format === 'web' ? t('openSite') : f.name}</span>
                    {fileTags(f.name).map((x) => (
                      <span key={x} className={`shrink-0 rounded px-1.5 py-0.5 text-[0.625rem] font-bold ${x === 'CAM' ? 'bg-red-600 text-white' : 'bg-white/15'}`}>
                        {x}
                      </span>
                    ))}
                    <span className="shrink-0 text-xs opacity-60">{[f.quality, fmtSize(f.size)].filter(Boolean).join(' · ')}</span>
                  </F>
                ))}
              </Zone>
            )}

            {cur?.episodes && (
              <>
                <h3 className="mt-9 text-sm font-semibold uppercase tracking-widest text-white/50">{t('episodes')}</h3>
                {seasons.length > 1 && (
                  <Zone className="no-scrollbar mt-3 flex gap-2 overflow-x-auto">
                    {seasons.map((s) => (
                      <Chip key={s} active={s === curSeason} onPress={() => setSeason(s)}>
                        {t('season')} {s}
                        {(() => { const st = seasonStat(s); return st.seen ? <span className="ml-1.5 opacity-70">{st.seen === st.total ? '✓' : `${st.seen}/${st.total}`}</span> : null; })()}
                      </Chip>
                    ))}
                  </Zone>
                )}
                {(() => {
                  const st = seasonStat(curSeason);
                  if (!st.total) return null;
                  return (
                    <div className="mt-4 rounded-xl bg-white/[0.04] px-4 py-3">
                      <div className="flex items-baseline justify-between gap-3 text-sm">
                        <span className="font-semibold">
                          {st.seen === st.total ? t('seasonDone') : `${st.seen} / ${st.total} ${t('episodesWatched')}`}
                        </span>
                        <span className="text-xs text-white/50">{Math.round((st.seen / st.total) * 100)}%</span>
                      </div>
                      {/* one segment per episode: full = watched, part-filled = how far you got */}
                      <div className="mt-2.5 flex gap-[3px]" aria-hidden>
                        {st.eps.map((ep) => {
                          const r = watchedRatio(epProg(curSeason, ep));
                          return (
                            <span key={ep} className="h-1.5 flex-1 overflow-hidden rounded-full bg-white/10">
                              <span className="block h-full rounded-full bg-brand" style={{ width: `${isWatched(epProg(curSeason, ep)) ? 100 : r * 100}%` }} />
                            </span>
                          );
                        })}
                      </div>
                    </div>
                  );
                })()}
                <Zone className="mt-3 grid gap-2 sm:grid-cols-2">
                  {cur.episodes
                    .filter((e) => e.season === curSeason)
                    .map((e) => {
                      const p = progress[`${title.key}|${e.season}x${e.episode}`];
                      const seen = isWatched(p), part = watchedRatio(p), next = !seen && e.episode === upNext(curSeason);
                      const left = p && p.dur > 0 && !seen ? Math.max(1, Math.round((p.dur - p.pos) / 60)) : 0;
                      return (
                        <F
                          key={e.season + 'x' + e.episode + e.files[0]?.url}
                          onPress={() => { const ef = epFiles(e); play(ef[0] ?? e.files[0], `S${e.season} E${e.episode}`, ef.slice(1), e); }}
                          // press and hold (or hold OK on the remote): mark watched / not watched by hand (#127)
                          onLongPress={() => {
                            const k = `${title.key}|${e.season}x${e.episode}`, lb = `${title.title} · S${e.season} E${e.episode}`;
                            if (seen) markUnwatched(k, lb);
                            else markWatched(k, p?.dur ?? 0, p?.dur ?? 0, lb, inRow && inOrder.indexOf(e) < inOrder.length - 1);
                            toast(seen ? t('markedUnwatched') : t('markedWatched'));
                          }}
                          title={t('holdToMark')}
                          className="relative flex items-center gap-3 overflow-hidden rounded-xl bg-white/5 px-4 py-3 text-left hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black"
                        >
                          <span
                            className={
                              'grid h-9 w-9 shrink-0 place-items-center rounded-lg text-sm font-bold ' +
                              (seen ? 'bg-brand text-white' : part > 0 ? 'bg-black/40 ring-2 ring-brand' : next ? 'bg-black/40 ring-2 ring-white/70' : 'bg-black/40')
                            }
                          >
                            {seen ? '✓' : e.episode}
                          </span>
                          <span className="min-w-0 flex-1">
                            <span className={'block truncate text-sm' + (seen ? ' opacity-60' : '')}>
                              {t('episode')} {e.episode}
                              {e.title && norm(e.title) !== norm(title.title) && !/^(episode|ep)\s*\d+$/i.test(e.title) ? <span className="opacity-60"> · {e.title}</span> : null}
                            </span>
                            {(seen || left > 0 || next) && (
                              <span className={'block text-[11px] ' + (seen ? 'text-brand [.is-focused_&]:text-black/60' : 'text-white/55 [.is-focused_&]:text-black/60')}>
                                {seen ? t('watched') : left > 0 ? `${Math.round(part * 100)}% · ${left} ${t('minLeft')}` : t('upNext')}
                              </span>
                            )}
                          </span>
                          {!isTV() && (() => {
                            const f = epFiles(e)[0] ?? e.files[0];
                            return f && (
                              <EpisodeDownload
                                url={f.url}
                                fileName={f.name || `${title.title} S${e.season}E${e.episode}.mp4`}
                                title={title.title}
                                titleKey={title.key}
                                subtitle={`S${e.season} E${e.episode}`}
                                poster={title.poster}
                                lang={lang}
                              />
                            );
                          })()}
                          {part > 0 && <span className="absolute bottom-0 left-0 h-1 bg-brand" style={{ width: `${Math.max(4, part * 100)}%` }} />}
                        </F>
                      );
                    })}
                </Zone>
              </>
            )}
            {!loading && !opts.length && <p className="mt-4 text-white/50">{t('notReachable')}</p>}
          </div>
        </div>
      </Zone>
      {trailerOpen && m?.trailer && (
        <div
          className="jl-modal fixed inset-0 z-50 flex items-center justify-center bg-black/90 p-4 backdrop-blur-sm"
          onClick={() => setTrailerOpen(false)}
        >
          <div className="relative w-full max-w-4xl overflow-hidden rounded-2xl bg-black shadow-2xl ring-1 ring-white/15" onClick={(e) => e.stopPropagation()}>
            <div className="flex items-center justify-between border-b border-white/10 px-4 py-2.5">
              <span className="truncate text-sm font-bold text-white">{m.title ?? title.title} — {lang === 'bn' ? 'ট্রেইলার' : 'Trailer'}</span>
              <F
                autoFocus
                onPress={() => setTrailerOpen(false)}
                className="grid h-8 w-8 place-items-center rounded-full bg-white/10 text-white hover:bg-white/20 [&.is-focused]:bg-white [&.is-focused]:text-black"
              >
                <X className="h-4 w-4" />
              </F>
            </div>
            <div className="aspect-video w-full bg-black">
              <TrailerFrame id={m.trailer} picture={m.backdrop} bn={lang === 'bn'} />
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
