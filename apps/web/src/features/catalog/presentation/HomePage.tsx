import type { Title } from '@janala/core';
import { Bookmark, BookmarkCheck, BookmarkPlus, FileVideo, Info, Play, Plus, SlidersHorizontal } from 'lucide-react';
import { useEffect, useMemo, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Logo } from '../../../components/Nav';
import { Row } from './Row';
import { ShareCornerButton } from '../../../components/ShareJanala';
import { useHubDownloads } from '../../downloads/data/hubDownloads';
import { DownloadsCornerButton, DownloadsRoundButton } from '../../downloads/presentation/DownloadButton';
import { BackdropMotion } from './BackdropMotion';
import { Poster } from './TitleCard';
import { Button, Empty, F, PageLoader, Zone } from '../../../components/ui';
import { directory, type FootballMatch } from '../../../lib/directory';
import { canBrowseServers } from '../../../lib/http';
import { t, useLang } from '../../../lib/i18n';
import { canPickFiles } from '../../../lib/localVideos';
import { MyVideosHome } from '../../local/presentation/MyVideosHome';
import { WebsiteWelcome } from './WebsiteWelcome';
import { isOldEngine, isTV } from '../../../lib/platform';
import { useStore } from '../../../lib/store';
import { toggleList, useList } from '../../../lib/mylist';
import { applyOrder, useHomeHidden, useHomeOrder } from '../../../lib/viewPrefs';

const LITE = isOldEngine();

function Hero({ titles }: { titles: Title[] }) {
  const nav = useNavigate();
  const [i, setI] = useState(0);
  const [hold, setHold] = useState(false);
  // while a trailer is playing the banner waits (rotates after ~40 s instead of 9 s)
  const [moving, setMoving] = useState(false);
  const title = titles[i % titles.length];
  // rotate every 9 s; pause while the remote/mouse is on the hero, and off in Lite/TV mode so scrolling never stutters
  useEffect(() => {
    if (LITE || titles.length < 2 || hold) return;
    const t = setInterval(() => document.visibilityState === 'visible' && setI((x) => (x + 1) % titles.length), moving ? 40000 : 9000);
    return () => clearInterval(t);
  }, [titles.length, hold, moving, i]);
  if (!title) return null;
  const m = title.meta;
  const go = () => nav('/title/' + encodeURIComponent(title.key));
  return (
    <div
      className="relative h-[64vh] min-h-[27.5rem] w-full overflow-hidden [contain:paint] md:h-[82vh]"
      onMouseEnter={() => setHold(true)}
      onMouseLeave={() => setHold(false)}
      onFocusCapture={() => setHold(true)}
      onBlurCapture={() => setHold(false)}
    >
      <div key={title.key} className="absolute inset-0 animate-fadeIn">
        <BackdropMotion title={title} delay={3500} onPlaying={setMoving} />
        {!m?.backdrop && (
          <div className="absolute bottom-[24%] right-[8%] hidden aspect-[2/3] h-[62%] rotate-[4deg] animate-cardIn overflow-hidden rounded-3xl shadow-2xl ring-1 ring-white/20 md:block">
            <Poster title={title} className="h-full w-full" />
          </div>
        )}
      </div>
      <div className="absolute inset-0 bg-gradient-to-r from-ink-950 via-ink-950/60 to-transparent" />
      <div className="absolute inset-0 bg-gradient-to-t from-ink-950 via-transparent to-ink-950/40" />
      <div className="absolute left-4 top-4 md:hidden">
        <Logo />
      </div>
      <Zone className="absolute bottom-[6%] left-4 right-4 max-w-2xl md:bottom-[22%] md:left-12 [@media(min-width:768px)_and_(min-height:601px)_and_(max-height:820px)]:!bottom-[31%] [@media(min-width:768px)_and_(max-height:600px)]:!bottom-[38%]">
        <div key={title.key} className="animate-pageIn">
          <div className="mb-3 flex items-center gap-2 text-xs font-semibold uppercase tracking-[.2em] text-white/70">
            <span className="h-1.5 w-1.5 rounded-full bg-brand" /> {title.type === 'series' ? 'Series' : 'Film'}
            {title.quality && <span className="rounded border border-white/30 px-1.5 py-0.5 tracking-normal">{title.quality}</span>}
            {title.addedAt && Date.now() - title.addedAt < 7 * 864e5 && <span className="rounded bg-brand px-1.5 py-0.5 tracking-normal text-white">{t('newBadge')}</span>}
          </div>
          <h1 className="text-4xl font-black leading-[1.05] drop-shadow-2xl md:text-6xl">{m?.title ?? title.title}</h1>
          <div className="mt-3 flex flex-wrap items-center gap-3 text-sm text-white/80">
            {title.year && <span>{title.year}</span>}
            {m?.rating && (
              <span className="inline-flex items-center gap-1.5 rounded-md bg-[#f5c518] px-1.5 py-0.5 text-xs font-black text-black">
                IMDb <span className="text-sm">{m.rating}</span>
              </span>
            )}
            {m?.genres?.slice(0, 3).map((g) => (
              <span key={g} className="text-white/60">
                {g}
              </span>
            ))}
          </div>
          {m?.overview && <p className="mt-4 line-clamp-3 max-w-xl text-[15px] leading-relaxed text-white/80 md:text-base">{m.overview}</p>}
        </div>
        <div className="mt-6 flex items-center gap-3">
          <Button autoFocus icon={<Play className="h-5 w-5 fill-current" />} onPress={go} className="px-7 text-base">
            {t('play')}
          </Button>
          <Button variant="glass" icon={<Info className="h-5 w-5" />} onPress={go} className="text-base">
            {t('moreInfo')}
          </Button>
        </div>
        {titles.length > 1 && (
          <div className="mt-6 flex gap-1.5 [@media(min-width:768px)_and_(max-height:820px)]:hidden" aria-hidden>
            {titles.map((x, j) => (
              <button
                key={x.key}
                tabIndex={-1}
                onClick={() => setI(j)}
                className={`h-1.5 overflow-hidden rounded-full bg-white/25 transition-all duration-500 ${j === i % titles.length ? 'w-8' : 'w-1.5 hover:bg-white/50'}`}
              >
                {j === i % titles.length && !hold && <span key={moving ? 'm' : 's'} className="block h-full origin-left bg-white" style={{ animation: `progress ${moving ? 40 : 9}s linear both` }} />}
              </button>
            ))}
          </div>
        )}
      </Zone>
    </div>
  );
}

/** Phones: one banner card like Janala Next — picture, name, year · rating · genres, Play and Watch later */
function PhoneHero({ titles }: { titles: Title[] }) {
  const nav = useNavigate();
  const later = useList('later');
  const title = titles.find((x) => x.meta?.backdrop) ?? titles[0];
  if (!title) return null;
  const m = title.meta;
  const go = () => nav('/title/' + encodeURIComponent(title.key));
  const saved = later.includes(title.key);
  return (
    <div className="mx-4 mt-3 md:hidden">
      <div role="button" tabIndex={-1} onClick={go} className="relative aspect-[16/10] w-full overflow-hidden rounded-2xl bg-ink-800 shadow-card">
        {m?.backdrop ? <img src={m.backdrop} alt="" className="h-full w-full object-cover" /> : <Poster title={title} className="h-full w-full" />}
        <div className="absolute inset-0 bg-gradient-to-b from-transparent from-35% to-black/90" />
        <div className="absolute inset-x-4 bottom-3.5">
          <h1 className="line-clamp-2 text-2xl font-black leading-[1.1]">{m?.title ?? title.title}</h1>
          <div className="mt-1.5 flex items-center gap-3 text-[13px] text-white/70">
            {title.year && <span>{title.year}</span>}
            {m?.rating && (
              <span className="inline-flex items-center gap-1">
                <span className="text-[#f5b301]">★</span>
                {m.rating}
              </span>
            )}
            {m?.genres?.length ? <span className="truncate">{m.genres.slice(0, 2).join(' · ')}</span> : null}
          </div>
          <div className="mt-2.5 flex gap-2.5" onClick={(e) => e.stopPropagation()}>
            <button type="button" onClick={go} className="flex items-center gap-1.5 rounded-full bg-white px-4 py-2 text-sm font-extrabold text-black active:scale-95">
              <Play className="h-4 w-4 fill-current" />
              {t('play')}
            </button>
            <button
              type="button"
              onClick={() => toggleList('later', title.key)}
              className="flex items-center gap-1.5 rounded-full border border-white/40 px-4 py-2 text-sm font-semibold text-white active:scale-95"
            >
              {saved ? <BookmarkCheck className="h-4 w-4" /> : <BookmarkPlus className="h-4 w-4" />}
              {saved ? (t('myList') === 'আমার তালিকা' ? 'যোগ হয়েছে' : 'Added') : t('myList') === 'আমার তালিকা' ? 'পরে দেখব' : 'Watch later'}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}

function Skeleton() {
  return (
    <div className="space-y-10 px-4 pt-[50vh] md:px-12">
      {[0, 1, 2].map((r) => (
        <div key={r}>
          <div className="mb-3 h-6 w-48 rounded bg-white/5" />
          <div className="flex gap-3 overflow-hidden">
            {Array.from({ length: 8 }).map((_, i) => (
              <div key={i} className="relative aspect-[2/3] w-[10rem] shrink-0 overflow-hidden rounded-xl bg-white/5">
                <div className="absolute inset-0 -translate-x-full animate-shimmer bg-gradient-to-r from-transparent via-white/5 to-transparent" />
              </div>
            ))}
          </div>
        </div>
      ))}
    </div>
  );
}

function liveClockLabel(clock: string) {
  const c = (clock || '').trim();
  return !c || c.toLowerCase() === 'live' ? 'LIVE NOW' : `LIVE ${c}`;
}

function TeamBadge({ logo, name }: { logo?: string; name: string }) {
  const [bad, setBad] = useState(false);
  if (!logo || bad) {
    const abbr = name.replace(/[^A-Za-z0-9]/g, '').slice(0, 2).toUpperCase() || '•';
    return <span className="grid h-4 w-4 shrink-0 place-items-center rounded-full bg-white/15 text-[8px] font-black text-white/90">{abbr}</span>;
  }
  return <img src={logo} alt="" loading="lazy" onError={() => setBad(true)} className="h-4 w-4 shrink-0 object-contain" />;
}

const HOME_SPORT_RE = /\b(sport|sports|espn|bein|tsport|t sport|sony ten|star sport|ptv sport|a sport|gtv|gazi|football|soccer|willow|eurosport)\b/i;

/** Shown on Home ONLY when a match is actually LIVE and this ISP has at least one reachable working sports channel */
function HomeLiveMatches() {
  const nav = useNavigate();
  const bn = useLang() === 'bn';
  const channels = useStore((s) => s.channels);
  const servers = useStore((s) => s.servers);
  const [live, setLive] = useState<FootballMatch[]>([]);

  const hasWorkingSport = useMemo(() => {
    const okServers = new Set(servers.filter((sv) => sv.enabled !== false && sv.reachable !== false).map((sv) => sv.id));
    return channels.some((c) => okServers.has(c.serverId) && HOME_SPORT_RE.test(`${c.name} ${c.category ?? ''}`));
  }, [channels, servers]);

  useEffect(() => {
    if (!hasWorkingSport) return;
    let alive = true;
    const load = () => {
      Promise.all([directory.football(), directory.cricket()]).then(([fb, cr]) => {
        if (!alive) return;
        setLive([...fb, ...cr].filter((m) => m.state === 'in').slice(0, 10));
      });
    };
    load();
    const id = window.setInterval(load, 120_000);
    return () => {
      alive = false;
      clearInterval(id);
    };
  }, [hasWorkingSport]);

  if (!hasWorkingSport || !live.length) return null;

  const openMatch = (m: FootballMatch) => {
    try {
      sessionStorage.setItem('janala:live-match', JSON.stringify(m));
    } catch {
      /* ignore */
    }
    nav('/live');
  };

  return (
    <section className="mb-6 px-4 md:px-12">
      <div className="mb-2.5 flex items-center justify-between gap-2">
        <div className="flex items-center gap-2.5">
          <span className="jl-live-dot h-2.5 w-2.5 rounded-full bg-red-500" />
          <h2 className="text-base font-extrabold tracking-tight text-white md:text-lg">{bn ? 'এখন লাইভ খেলা' : 'Live Matches Now'}</h2>
        </div>
        <button type="button" onClick={() => nav('/live')} className="text-xs font-bold text-emerald-400 hover:underline">
          {bn ? 'সব দেখুন →' : 'See all →'}
        </button>
      </div>
      <Zone className="no-scrollbar flex gap-3 overflow-x-auto pb-1">
        {live.map((m) => (
          <F
            key={m.id}
            onPress={() => openMatch(m)}
            className="w-56 shrink-0 rounded-2xl border border-white/10 bg-ink-900/90 p-3 text-left transition hover:bg-white/10 [&.is-focused]:border-white [&.is-focused]:bg-white [&.is-focused]:text-black"
          >
            <div className="mb-2 flex items-center justify-between gap-2 text-[11px]">
              <span className="truncate font-semibold opacity-70">{m.code === 'cricket' ? '🏏' : '⚽'} {m.league}</span>
              <span className="inline-flex shrink-0 items-center gap-1 rounded bg-red-600 px-1.5 py-0.5 font-black text-white">
                <span className="jl-live-dot h-1.5 w-1.5 rounded-full bg-white" />
                {liveClockLabel(m.clock)}
              </span>
            </div>
            <div className="flex items-center justify-between gap-2 text-xs font-bold">
              <span className="flex min-w-0 items-center gap-1.5 truncate">
                <TeamBadge logo={m.homeLogo} name={m.home} />
                <span className="truncate">{m.home}</span>
              </span>
              <span className="shrink-0 font-black tabular-nums">{m.homeScore}</span>
            </div>
            <div className="mt-1 flex items-center justify-between gap-2 text-xs font-bold">
              <span className="flex min-w-0 items-center gap-1.5 truncate">
                <TeamBadge logo={m.awayLogo} name={m.away} />
                <span className="truncate">{m.away}</span>
              </span>
              <span className="shrink-0 font-black tabular-nums">{m.awayScore}</span>
            </div>
          </F>
        ))}
      </Zone>
    </section>
  );
}

export function Home() {
  const lang = useLang();
  const nav = useNavigate();
  const downloads = useHubDownloads();
  const hasDownloads = downloads.available && downloads.items.length > 0;
  const baseRows = useStore((s) => s.rows);
  const catalog = useStore((s) => s.catalog);
  const later = useList('later');
  const favs = useList('fav');
  // Watch later + Favourites sit right after "Continue watching" (or first)
  const homeHidden = useHomeHidden();
  const allRows = useMemo(() => {
    const want = new Set([...later, ...favs]);
    const byKey = new Map<string, Title>();
    if (want.size) {
      for (const x of catalog) {
        if (want.has(x.key)) {
          byKey.set(x.key, x);
          if (byKey.size === want.size) break;
        }
      }
    }
    const pick = (keys: string[]) => keys.map((k) => byKey.get(k)).filter((x): x is Title => !!x);
    const mine = [
      { id: 'later', title: 'Watch later', titleBn: 'পরে দেখব', items: pick(later) },
      { id: 'fav', title: 'Favourites', titleBn: 'পছন্দের', items: pick(favs) },
    ].filter((r) => r.items.length);
    if (!mine.length) return baseRows;
    const i = baseRows.findIndex((r) => r.id === 'continue');
    return [...baseRows.slice(0, i + 1), ...mine, ...baseRows.slice(i + 1)];
  }, [baseRows, catalog, later, favs]);
  // the viewer's own Home: rows switched off in "Customize Home" are left out
  const order = useHomeOrder();
  // the viewer's Home: rows switched off in "Customize Home" are left out, the rest in the viewer's order
  const rows = useMemo(() => {
    const rank = new Map(applyOrder(allRows.map((r) => r.id), order).map((id, i) => [id, i]));
    return allRows.filter((r) => !homeHidden.has(r.id)).sort((a, b) => (rank.get(a.id) ?? 1e6) - (rank.get(b.id) ?? 1e6));
  }, [allRows, homeHidden, order]);
  const [activeRow, setActiveRow] = useState(0);
  const ready = useStore((s) => s.ready);
  const scanning = useStore((s) => s.starting || s.scan.active || s.probing?.active || s.discovery?.active || s.servers.some((x) => x.enabled !== false && x.reachable === undefined));
  // up to 6 featured titles: trending/new ones with artwork first
  const heroes = useMemo(() => {
    if (homeHidden.has('hero')) return [];
    const pool = allRows.find((r) => r.id === 'trending')?.items ?? allRows.find((r) => r.id === 'new')?.items ?? [];
    const withArt = pool.filter((x) => x.meta?.backdrop);
    return (withArt.length >= 3 ? withArt : [...withArt, ...pool.filter((x) => !x.meta?.backdrop)]).filter((x) => !x.tags.includes('CAM')).slice(0, 6);
  }, [allRows, homeHidden]);

  // the website without Janala Hub: two clear ways in (app / Hub in Bangladesh, own videos abroad)
  if (!canBrowseServers()) return <WebsiteWelcome />;
  if (!allRows.length)
    return !ready || scanning ? (
      <PageLoader label={t('scanning')} />
    ) : (
      <Empty
        icon={<Plus className="h-8 w-8" />}
        title={t('emptyTitle')}
        sub={t('emptySub')}
        action={
          <div className="flex flex-col items-center gap-3">
            <Button autoFocus onPress={() => nav('/servers')}>
              {t('addServer')}
            </Button>
            <MyVideosLink />
          </div>
        }
      />
    );

  return (
    <div className="relative pb-10">
      {/* desktop top-right Downloads & Share buttons (Support & Feedback lives in the global floating corner dock) */}
      {!isTV() && (
        <div className="fixed right-6 top-5 z-30 hidden items-center gap-2 md:flex">
          <DownloadsCornerButton lang={lang} />
          <ShareCornerButton />
        </div>
      )}
      {/* phones: clean logo + Share + My List on top (Support & Feedback lives in the floating corner dock) */}
      {!isTV() && (
        <>
          <div className="flex items-center justify-between gap-2 px-4 pt-[calc(env(safe-area-inset-top)+0.75rem)] md:hidden">
            <div className="shrink-0 origin-left scale-90">
              <Logo />
            </div>
            <div className="flex shrink-0 items-center gap-2">
              <ShareCornerButton />
              <button
                type="button"
                onClick={() => nav('/mylist')}
                title={t('myList')}
                aria-label={t('myList')}
                className="inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-full border border-white/15 bg-ink-900 text-white transition active:scale-95"
              >
                <Bookmark className="h-4 w-4 text-brand" />
              </button>
              {/* there is no room for both: the Downloads page has a My videos button too */}
              {hasDownloads ? <DownloadsRoundButton lang={lang} /> : canPickFiles() && (
                <button
                  type="button"
                  onClick={() => nav('/myvideos')}
                  title={t('myVideos')}
                  aria-label={t('myVideos')}
                  className="inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-full border border-white/15 bg-ink-900 text-white transition active:scale-95"
                >
                  <FileVideo className="h-4 w-4 text-amber-400" />
                </button>
              )}
              <button
                type="button"
                onClick={() => nav('/customize')}
                title={lang === 'bn' ? 'হোম সাজান' : 'Customize Home'}
                aria-label={lang === 'bn' ? 'হোম সাজান' : 'Customize Home'}
                className="inline-flex h-9 w-9 shrink-0 cursor-pointer items-center justify-center rounded-full border border-white/15 bg-ink-900 text-white transition active:scale-95"
              >
                <SlidersHorizontal className="h-4 w-4" />
              </button>
            </div>
          </div>
          {heroes.length > 0 && <PhoneHero titles={heroes} />}
        </>
      )}
      <div className="hidden md:block">{heroes.length > 0 && <Hero titles={heroes} />}</div>
      {/* the rows reach up into the big banner; without a banner they start below the Share button (#193) */}
      <div className={`relative z-10 mt-5 ${heroes.length > 0 ? 'md:-mt-32' : 'md:mt-20'}`}>
        {!homeHidden.has('live-matches') && <HomeLiveMatches />}
        {/* "New: your own videos" once, then the viewer's own videos as a row (same as Janala Next) */}
        {!homeHidden.has('my-videos') && <MyVideosHome />}
        {rows.map((r, idx) =>
          LITE && Math.abs(idx - activeRow) > 3 ? (
            <section key={r.id} className="row-section mb-6 md:mb-9" style={{ height: 290 }} aria-hidden="true" />
          ) : (
            <Row key={r.id} row={r} onRowFocus={LITE ? () => setActiveRow(idx) : undefined} />
          ),
        )}
        {/* choose what Home shows (also in Settings) */}
        <Zone className="flex justify-center px-4 pb-8 pt-2">
          <Button variant="glass" icon={<SlidersHorizontal className="h-5 w-5" />} onPress={() => nav('/customize')} className="text-sm">
            {lang === 'bn' ? 'হোম সাজান' : 'Customize Home'}
          </Button>
        </Zone>
      </div>
    </div>
  );
}

/** no BDIX here (e.g. abroad): Janala still plays the viewer's own movies */
function MyVideosLink() {
  const nav = useNavigate();
  const bn = useLang() === 'bn';
  if (!canPickFiles()) return null;
  return (
    <div className="mt-4 flex flex-col items-center gap-2">
      <span className="text-sm text-white/50">{bn ? 'বাংলাদেশের বাইরে, বা এখানে BDIX নেই?' : 'Outside Bangladesh, or no BDIX here?'}</span>
      <Button variant="glass" icon={<FileVideo className="h-5 w-5" />} onPress={() => nav('/myvideos')}>
        {bn ? 'এই ডিভাইসের ভিডিও দেখুন' : 'Watch a video from this device'}
      </Button>
    </div>
  );
}
