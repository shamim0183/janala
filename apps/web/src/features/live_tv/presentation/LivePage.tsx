/**
 * The Live TV page: channel tiles, category tabs, search, favourites, the small player and full screen, and the
 * football schedule. Next twin: live_screen.dart.
 * ট্যাব ও কোন চ্যানেল কোথায়: ../domain/liveCats.ts। চ্যানেল চেকের নিয়ম: lib/channelHealth.ts।
 */
import { CopyTries, StallGuard, type Channel } from '@janala/core';
import { ArrowLeft, Bell, BellRing, Heart, List, Maximize2, Mic, Minimize2, Radio, RefreshCw, Search as SearchIcon, SkipBack, SkipForward, Tv, X, RectangleHorizontal, VolumeX } from 'lucide-react';
import { VolumeControl } from '../../playback/presentation/VolumeControl';
import { setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { memo, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Button, Chip, Empty, F, FocusWrap, LoaderRing, Zone } from '../../../components/ui';
import { PopupLangToggle } from '../../sync/presentation/SyncPanels';
import { Video } from '../../playback/presentation/Video';
import { AvVideo, avplay } from '../../playback/presentation/AvVideo';
import { SleepButton } from '../../playback/presentation/SleepTimer';
import { freshChannelUrl, lineWorks, reportChannelFailed, reportCopyFailed } from '../../../lib/engine';
import { calmHealth, channelPlayed, healthyChannels, holdHealth, liveFullFirst, playsHere, speedHere, useHealthProgress, useHealthRuns, useHealthVersion, useHealthWaiting } from '../../../lib/channelHealth';
import { useHomeHidden, useLiveHidden } from '../../../lib/viewPrefs';
import { t, useLang } from '../../../lib/i18n';
import { guardBack, cancelMatchNotify, immersive, playNativeLive, scheduleMatchNotify, type LiveList } from '../../../lib/native';
import { isAndroid, isTV } from '../../../lib/platform';
import { search as findChannels } from '../../../lib/chanMatch';
import { pcPlayerChosen, playInPcPlayer } from '../../../lib/pcPlayers';
import { genericLogos, realLogo } from '../../../lib/channelLogo';
import { listenAll, voiceSupported } from '../../../lib/native';
import { channelResult } from '../../../lib/problems';
import { clearLiveActivity, setLiveActivity } from '../../../lib/livePresence';
import { directory, type FootballMatch } from '../../../lib/directory';
import { liveKey as keyOf } from '../domain/liveKey';
import { channelHostLabel, channelQuality } from '../domain/broadcasterRules';
import { isLiveHidden, liveCatLabel, liveCatRank, liveInfo, liveInfoOfCopies } from '../domain/liveCats';
import { LiveCatChip } from './LiveCatChip';
import { LiveSideList } from './LiveSideList';
import { TvSideList, type TvSideListHandle } from './TvSideList';
import { forgetProbes, probeChannelActive, resolveExclusiveActiveChannels } from '../data/ispChannelProber';
import { toast, useStore } from '../../../lib/store';
import { whenSleep } from '../../../lib/sleepTimer';
import { onLiveFavs, pushSyncSoon } from '../../../lib/sync';

function ChannelLogo({ c }: { c: Channel }) {
  const [bad, setBad] = useState(false);
  if (!c.logo || bad)
    return (
      <span className="px-2 text-center text-sm font-black leading-tight text-black/70">
        {c.name
          .replace(/\b(HD|TV)\b/g, '')
          .trim()
          .slice(0, 14)}
      </span>
    );
  return <img src={c.logo} alt="" loading="lazy" onError={() => setBad(true)} className="max-h-[80%] max-w-[85%] object-contain" />;
}

/** Prefer clean display names without leading playlist numbers like "18." */
const hasLeadingNum = (name: string) => /^\s*\d+[\s.\-_:)\]]+/.test(name);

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

const FB_MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const FB_DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
function bdParts(iso: string) {
  const t = Date.parse(iso);
  if (Number.isNaN(t)) return null;
  const d = new Date(t + 6 * 3600_000);
  return { y: d.getUTCFullYear(), m: d.getUTCMonth(), day: d.getUTCDate(), w: d.getUTCDay(), hh: String(d.getUTCHours()).padStart(2, '0'), mm: String(d.getUTCMinutes()).padStart(2, '0') };
}
function fbDateHeader(iso: string, bn: boolean) {
  const p = bdParts(iso);
  if (!p) return bn ? 'আসন্ন' : 'Upcoming';
  const now = new Date(Date.now() + 6 * 3600_000);
  if (p.y === now.getUTCFullYear() && p.m === now.getUTCMonth() && p.day === now.getUTCDate()) return bn ? 'আজ' : 'Today';
  return `${p.day} ${FB_MONTHS[p.m]} (${FB_DAYS[p.w]})`;
}

const bnNum = (n: number) => String(n).replace(/\d/g, (d) => '০১২৩৪৫৬৭৮৯'[+d]);

/** how many channels play on this internet: counts up while the check runs, the final number after it.
 *  On its own, so a step of the check doesn't redraw thousands of channels. */
function LiveCheckStrip({ bn, works }: { bn: boolean; works: number }) {
  const p = useHealthProgress();
  const waiting = useHealthWaiting();
  const found = bn ? `আপনার ইন্টারনেটে ${bnNum(works)}টি চ্যানেল চলে` : `${works} channels play on your internet`;
  if (!p) return works ? <p className="mt-3 text-xs font-semibold text-emerald-400/90">✓ {found}</p> : null;
  return (
    <div className="mt-3">
      <p className="text-xs font-semibold text-white/55">
        <span className="text-emerald-400/90">{found}</span>
        {' · '}
        {waiting
          ? bn
            ? `দেখার সময় ধীরে চেক চলছে ${bnNum(p[0])} / ${bnNum(p[1])}`
            : `checking slowly while you watch ${p[0]} / ${p[1]}`
          : bn
            ? `চেক চলছে ${bnNum(p[0])} / ${bnNum(p[1])}`
            : `checking ${p[0]} / ${p[1]}`}
      </p>
      <div className="mt-1.5 h-1 overflow-hidden rounded-full bg-white/10">
        <div className="h-full bg-brand transition-all" style={{ width: `${Math.round((p[0] / Math.max(1, p[1])) * 100)}%` }} />
      </div>
    </div>
  );
}

/** one channel in the grid. Drawn again only when something on it changes, not on every step of the channel check. */
const ChannelTile = memo(function ChannelTile({ c, fav, on, sure, bn, onPick, onFav }: { c: Channel; fav: boolean; on: boolean; sure: boolean; bn: boolean; onPick: (c: Channel) => void; onFav: (c: Channel) => void }) {
  return (
    <F
      onPress={() => onPick(c)}
      className={`group relative flex flex-col items-center gap-2 rounded-2xl p-3 transition-transform duration-200 hover:-translate-y-1 ${on ? 'bg-white/15 ring-2 ring-brand' : 'bg-white/5 hover:bg-white/10'} [&.is-focused]:scale-105 [&.is-focused]:bg-white [&.is-focused]:text-black`}
    >
      <div className={`relative grid aspect-video w-full place-items-center overflow-hidden rounded-xl bg-white ${sure ? '' : 'opacity-50'}`}>
        <ChannelLogo c={c} />
      </div>
      {/* the ♥: a big invisible area in the tile's corner around a small circle, so a finger doesn't start the channel instead */}
      <span
        role="button"
        tabIndex={-1}
        title={fav ? (bn ? 'পছন্দের তালিকা থেকে সরান' : 'Remove from Favourites') : bn ? 'পছন্দের তালিকায় যোগ করুন' : 'Add to Favourites'}
        aria-label={fav ? 'Remove from Favourites' : 'Add to Favourites'}
        onClick={(e) => {
          e.stopPropagation();
          e.preventDefault();
          onFav(c);
        }}
        className="group/fav absolute right-0 top-0 grid h-11 w-11 cursor-pointer place-items-center"
      >
        <span
          className={`grid h-7 w-7 place-items-center rounded-full transition group-active/fav:scale-90 ${
            fav ? 'bg-rose-600 text-white shadow' : 'bg-black/55 text-white/85 group-hover/fav:bg-black/75'
          }`}
        >
          <Heart className={`h-4 w-4 ${fav ? 'fill-current' : ''}`} />
        </span>
      </span>
      {/* a long name without spaces must not push the page wider than the phone */}
      <span className={`line-clamp-1 max-w-full break-all text-center text-xs font-semibold ${sure ? '' : 'opacity-60'}`}>{c.name}</span>
    </F>
  );
});

/** channels drawn at first, and added each time the end of the list comes near */
const STEP = 60;
/** apps before 0.40: how many times the big player may open again for another server's copy */
const OLD_REOPENS = 2;
/** a channel watched this long in the big player really plays */
const PLAYED_MS = 5000;

function saveFavs(keys: string[]) {
  try {
    localStorage.setItem('janala:live-favs', JSON.stringify(keys));
  } catch {
    /* ignore */
  }
  pushSyncSoon();
}

export function Live() {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const rawAll = useStore((s) => s.channels);
  const [favKeys, setFavKeys] = useState<string[]>(() => {
    try {
      const arr = JSON.parse(localStorage.getItem('janala:live-favs') || '[]');
      return Array.isArray(arr) ? arr.filter((x): x is string => typeof x === 'string') : [];
    } catch {
      return [];
    }
  });
  // hearts changed on a linked device
  useEffect(() => onLiveFavs(setFavKeys), []);
  const favSet = useMemo(() => new Set(favKeys), [favKeys]);
  const isFav = useCallback((c: Channel) => favSet.has(keyOf(c)), [favSet]);
  // only the channels that play on this internet, minus the categories the viewer hid; favourites always stay
  const healthV = useHealthVersion();
  const hiddenCats = useLiveHidden();
  const homeHidden = useHomeHidden();
  const all = useMemo(() => {
    const ok = healthyChannels(rawAll, isFav);
    return hiddenCats.size ? ok.filter((c) => isFav(c) || !isLiveHidden(liveInfo(c).cats, hiddenCats)) : ok;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [rawAll, healthV, hiddenCats, isFav]);
  const servers = useStore((s) => s.servers);
  // opens where you left off: same category, same channel
  const [cat, setCatRaw] = useState(() => {
    try {
      const last = localStorage.getItem('janala:live-cat') || 'all';
      return last === 'Bangla' ? 'Bangladesh' : last; // one category until 22 Dec 2026
    } catch {
      return 'all';
    }
  });
  const setCat = (c: string) => {
    setCatRaw(c);
    try {
      localStorage.setItem('janala:live-cat', c);
    } catch {
      /* no storage */
    }
  };
  /** a heart pressed in the full-screen player's list */
  const keepFav = useCallback((k: string, on: boolean) => {
    setFavKeys((prev) => {
      if (prev.includes(k) === on) return prev;
      const next = on ? [k, ...prev] : prev.filter((x) => x !== k);
      saveFavs(next);
      return next;
    });
  }, []);
  const toggleFav = useCallback(
    (c: Channel) => {
      const k = keyOf(c);
      setFavKeys((prev) => {
        const has = prev.includes(k);
        const next = has ? prev.filter((x) => x !== k) : [k, ...prev];
        saveFavs(next);
        toast(has ? (bn ? `${c.name} পছন্দের তালিকা থেকে সরানো হয়েছে` : `Removed ${c.name} from Favourites`) : bn ? `${c.name} পছন্দের তালিকায় যোগ হয়েছে ♥` : `Added ${c.name} to Favourites ♥`);
        return next;
      });
    },
    [bn],
  );
  const [cur, setCur] = useState<Channel | null>(null);
  // n changes on every attempt, so a retry with the same URL still restarts the player
  const [play, setPlay] = useState<{ src: string; n: number } | null>(null);
  const [down, setDown] = useState(false);
  const [muted, setMuted] = useState(false);
  // a channel is starting: the loader sits in the middle of the picture until it plays
  const [live, setLive] = useState(false);
  useEffect(() => setLive(false), [play?.n]);
  /** big channel name after a change, for a few seconds */
  const [banner, setBanner] = useState(false);
  const bannerTimer = useRef<number>();
  /** which copy of the channel is playing (alt = index among its servers) and whether we already asked for a fresh session */
  const attempt = useRef({ key: '', alt: 0, again: false, n: 0 });
  const box = useRef<HTMLDivElement>(null);

  // Full screen (phone): fills the screen and hides the status/navigation bars. Turning the phone
  // sideways enters it, upright leaves it (like YouTube); the icon on the video or Back also leaves.
  // Desktop browsers use the real Fullscreen API.
  const [full, setFull] = useState(false);
  // full screen on a long phone: stretch the picture to the whole screen (no black sides, nothing cut
  // off — TV channels are 16:9, phones much longer) or show it as it is. Filling is the default; the
  // choice is remembered.
  const [fill, setFill] = useState(() => {
    try {
      return localStorage.getItem('janala:live-fill') !== '0';
    } catch {
      return true;
    }
  });
  const toggleFill = () =>
    setFill((f) => {
      try {
        localStorage.setItem('janala:live-fill', f ? '0' : '1');
      } catch {
        /* private mode */
      }
      return !f;
    });
  const fullRef = useRef(false);
  const playRef = useRef(play);
  playRef.current = play;
  // Keep player controls hidden until mouse/touch interaction, then auto-hide: after 3 seconds, the phone's small player after 5
  const androidPhone = isAndroid() && !isTV();
  const [chrome, setChrome] = useState(false);
  const [sleepMenu, setSleepMenu] = useState(false);
  const miniButtons = chrome || down; // the phone's small player: ✕ and full screen (always there when nothing plays)
  const chromeT = useRef<ReturnType<typeof setTimeout>>();
  const pokeChrome = useCallback(() => {
    setChrome(true);
    clearTimeout(chromeT.current);
    chromeT.current = setTimeout(() => setChrome(false), androidPhone && !fullRef.current ? 5000 : 3000);
  }, [androidPhone]);
  const hideChromeNow = useCallback(() => {
    if (fullRef.current || androidPhone) return; // a finger never "leaves" the picture
    clearTimeout(chromeT.current);
    setChrome(false);
  }, [androidPhone]);
  useEffect(() => () => clearTimeout(chromeT.current), []);
  useEffect(() => {
    if (androidPhone && cur) pokeChrome(); // a channel was picked
  }, [androidPhone, cur, pokeChrome]);
  // PC / browser: the real full-screen state, so the button can leave it and show the right icon
  const [pcFull, setPcFull] = useState(false);
  useEffect(() => {
    const on = () => {
      setPcFull(!!document.fullscreenElement);
      pokeChrome();
    };
    document.addEventListener('fullscreenchange', on);
    return () => document.removeEventListener('fullscreenchange', on);
  }, [pokeChrome]);
  // PC: F toggles full screen, like the movie player (not while typing in a box)
  useEffect(() => {
    if (isAndroid() || isTV()) return;
    const onKey = (e: KeyboardEvent) => {
      if ((e.key !== 'f' && e.key !== 'F') || e.ctrlKey || e.metaKey || e.altKey) return;
      const el = e.target as HTMLElement | null;
      if (el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.isContentEditable)) return;
      e.preventDefault();
      if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
      else box.current?.requestFullscreen?.().catch(() => {});
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);
  const enterFull = (rotate: boolean) => {
    if (!isAndroid()) {
      if (document.fullscreenElement) {
        document.exitFullscreen().catch(() => {});
        return;
      }
      box.current?.requestFullscreen?.().catch(() => {});
      return;
    }
    if (fullRef.current) return;
    fullRef.current = true;
    setFull(true);
    pokeChrome();
    immersive(true, rotate);
  };
  const exitFull = () => {
    if (!isAndroid()) {
      if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
      return;
    }
    if (!fullRef.current) return;
    fullRef.current = false;
    setFull(false);
    pokeChrome();
    immersive(false);
  };
  useEffect(() => {
    if (isTV() || !isAndroid()) return;
    const mq = matchMedia('(orientation: landscape)');
    // only a playing channel follows the phone; without one, turning just turns the list
    const onTurn = () => (!mq.matches ? exitFull() : playRef.current && enterFull(false));
    mq.addEventListener('change', onTurn);
    const freeBack = guardBack(() => {
      if (!fullRef.current) return false;
      exitFull();
      return true;
    });
    return () => {
      mq.removeEventListener('change', onTurn);
      freeBack();
      if (fullRef.current) immersive(false);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  const video = useRef<HTMLVideoElement | null>(null);
  // the stream player's code is fetched when the page opens, so the first channel doesn't wait for it
  useEffect(() => void import('hls.js').catch(() => {}), []);

  // Only servers that are switched on AND answer on this network. Channels saved from a server that
  // works somewhere else (office ISP, another area) are listed but can never play here.
  const rank = useMemo(() => {
    const m = new Map<string, number>();
    servers
      .filter((s) => s.enabled !== false && s.reachable !== false)
      .sort((a, b) => (a.latencyMs ?? 9e9) - (b.latencyMs ?? 9e9))
      .forEach((s, i) => m.set(s.id, i));
    return m;
  }, [servers]);

  const [deadKeys, setDeadKeys] = useState<Set<string>>(() => new Set());
  const [livePick, setLivePick] = useState<Record<string, Channel>>({});

  // The order (what plays here first, the quick ones before the slow ones) is set when the page or a category opens and
  // when a check finishes while the top of the list shows. In between nothing moves under the viewer's finger.
  const runs = useHealthRuns();
  const [sortedRun, setSortedRun] = useState(runs);
  useEffect(() => {
    if ((document.scrollingElement?.scrollTop ?? 0) < 200) setSortedRun(runs);
  }, [runs]);
  const speed = useMemo(() => {
    const m = new Map<string, number>(); // 0 fast · 1 normal · 2 slow · 3 not checked yet
    for (const c of rawAll) {
      const v = playsHere(c) ? speedHere(c) : 3;
      const k = keyOf(c);
      m.set(k, Math.min(v, m.get(k) ?? 3));
    }
    return m;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [rawAll, cat, sortedRun]);

  // same channel on several servers → shown once; the fastest/verified working server plays, the others are fallbacks
  const groups = useMemo(() => {
    const g = new Map<string, Channel[]>();
    const copyStep = (c: Channel) => (!rank.has(c.serverId) ? 3 : !playsHere(c) ? 2 : speedHere(c) === 2 ? 1 : 0);
    const off = new Set(servers.filter((s) => s.enabled === false).map((s) => s.id));
    for (const c of all) {
      // a favourite stays (dimmed) also while its server doesn't answer, unless the viewer switched that server off
      if (!rank.has(c.serverId) && (off.has(c.serverId) || !isFav(c))) continue;
      const k = keyOf(c);
      const list = g.get(k);
      if (list) list.push(c);
      else g.set(k, [c]);
    }
    for (const list of g.values()) {
      list.sort(
        (a, b) =>
          // a copy that plays here and isn't slow, then the best picture (Full HD before HD before SD), then the quickest
          (copyStep(a) - copyStep(b)) ||
          (channelQuality(b.name) - channelQuality(a.name)) ||
          (speedHere(a) - speedHere(b)) ||
          ((rank.get(a.serverId) ?? 9999) - (rank.get(b.serverId) ?? 9999)) ||
          (Number(hasLeadingNum(a.name)) - Number(hasLeadingNum(b.name))) ||
          (Number(!a.logo) - Number(!b.logo)),
      );
    }
    return g;
  }, [all, rank, servers, isFav]);
  // logo pictures that are one playlist's stamp on many channels (counted once per channel list)
  const stamps = useMemo(() => genericLogos(all), [all]);
  const best = useMemo(() => {
    const m = new Map<string, number>();
    for (const [k, l] of groups) m.set(k, Math.max(...l.map((x) => channelQuality(x.name))));
    return m;
  }, [groups]);
  // where each channel belongs (all its copies together): Bangladesh first in every list, then India Bangla
  const info = useMemo(() => {
    const m = new Map<string, ReturnType<typeof liveInfoOfCopies>>();
    for (const [k, l] of groups) m.set(k, liveInfoOfCopies(l));
    return m;
  }, [groups]);
  const catsOf = (c: Channel) => info.get(keyOf(c))?.cats ?? liveInfo(c).cats;
  // the same tile object as long as nothing on it changed, so it isn't drawn again
  const shown = useRef(new Map<string, { from: Channel; c: Channel }>());
  const channels = useMemo(
    () =>
      [...groups.entries()]
        .filter(([k]) => !deadKeys.has(k) || favSet.has(k))
        .map(([k, l]) => {
          const picked = livePick[k] ?? l[0];
          // Use the cleanest display name & logo from the group while keeping the verified working URL
          const cleanNamed = l.find((x) => !hasLeadingNum(x.name)) ?? picked;
          // a playlist's stamp ("IPTV NETWORK" on every channel) is no logo: another copy's own logo, else the name
          const own = realLogo(picked, stamps) ?? l.map((x) => realLogo(x, stamps)).find(Boolean);
          if (cleanNamed.name === picked.name && own === picked.logo) return picked;
          const had = shown.current.get(k);
          if (had?.from === picked && had.c.name === cleanNamed.name && had.c.logo === own) return had.c;
          const c = { ...picked, name: cleanNamed.name, logo: own };
          shown.current.set(k, { from: picked, c });
          return c;
        })
        // every list (each category, All): Bangladesh, India Bangla, the rest; inside each what answers quickest here (in steps),
        // then the best picture: 4K, Full HD, HD, then SD
        // (a channel counts as its best copy's quality, even when shown under a cleaner name)
        .sort((a, b) => (info.get(keyOf(b))?.region ?? 0) - (info.get(keyOf(a))?.region ?? 0) || (speed.get(keyOf(a)) ?? 3) - (speed.get(keyOf(b)) ?? 3) || (best.get(keyOf(b)) ?? 2) - (best.get(keyOf(a)) ?? 2) || (rank.get(a.serverId) ?? 9999) - (rank.get(b.serverId) ?? 9999)),
    [groups, rank, deadKeys, favSet, livePick, stamps, best, info, speed],
  );
  // the channels that were checked and play here: only these are counted, the rest are shown dimmed until their check
  const works = useMemo(() => {
    const s = new Set<string>();
    for (const c of channels) if (groups.get(keyOf(c))?.some((x) => rank.has(x.serverId) && playsHere(x))) s.add(keyOf(c));
    return s;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [channels, groups, rank, healthV]);
  // each category in use, with how many of its channels play here
  const catCount = useMemo(() => {
    const counts = new Map<string, number>();
    for (const c of channels) for (const g of catsOf(c)) if (!hiddenCats.has(g)) counts.set(g, (counts.get(g) ?? 0) + (works.has(keyOf(c)) ? 1 : 0));
    return counts;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [channels, works, info, hiddenCats]);
  const cats = useMemo(() => ['all', '__fav__', ...[...catCount.keys()].sort((a, b) => liveCatRank(a) - liveCatRank(b))], [catCount]);
  const [fbMatches, setFbMatches] = useState<FootballMatch[]>([]);
  const [crMatches, setCrMatches] = useState<FootballMatch[]>([]);
  const [sportTab, setSportTab] = useState<'football' | 'cricket'>('football');
  const [activeChans, setActiveChans] = useState<Record<string, Channel | null>>({});
  const matches = sportTab === 'cricket' ? crMatches : fbMatches;
  useEffect(() => {
    let alive = true;
    const load = () => {
      void directory.football().then((ms) => alive && setFbMatches(ms));
      void directory.cricket().then((ms) => alive && setCrMatches(ms));
    };
    load();
    const id = window.setInterval(load, 120_000);
    return () => {
      alive = false;
      clearInterval(id);
    };
  }, []);
  useEffect(() => {
    if (!channels.length) return;
    let alive = true;
    const liveList = [...fbMatches, ...crMatches].filter((m) => m.state === 'in').slice(0, 20);
    if (!liveList.length) return;
    void resolveExclusiveActiveChannels(liveList, channels).then((assigned) => {
      if (!alive) return;
      setActiveChans((prev) => ({ ...prev, ...assigned }));
    });
    return () => {
      alive = false;
    };
  }, [fbMatches, crMatches, channels]);
  const [scoreOnlyMatch, setScoreOnlyMatch] = useState<FootballMatch | null>(null);
  const watchMatch = async (m: FootballMatch) => {
    let ch: Channel | null | undefined;
    if (Object.prototype.hasOwnProperty.call(activeChans, m.id)) {
      ch = activeChans[m.id];
    } else {
      const liveList = [...fbMatches, ...crMatches].filter((x) => x.state === 'in').slice(0, 10);
      const assigned = await resolveExclusiveActiveChannels(liveList.length ? liveList : [m], channels);
      setActiveChans((prev) => ({ ...prev, ...assigned }));
      ch = assigned[m.id];
    }
    if (!ch) {
      setScoreOnlyMatch(m);
      return;
    }
    const sportCat = cats.find((c) => /sport/i.test(c));
    if (sportCat) setCat(sportCat);
    setFbOpen(false);
    pickRef.current(ch);
    toast(bn ? `${m.home} vs ${m.away} — ${ch.name} চালু হচ্ছে` : `${m.home} vs ${m.away} — opening ${ch.name}`);
  };
  const [fbOpen, setFbOpen] = useState(false);
  const [fbLeague, setFbLeague] = useState('');
  const [fbRefreshing, setFbRefreshing] = useState(false);
  const [fbNotify, setFbNotify] = useState<string[]>(() => {
    try { return JSON.parse(localStorage.getItem('janala:fb-notify') || '[]'); } catch { return []; }
  });
  const toggleNotify = (m: FootballMatch) => {
    const has = fbNotify.includes(m.id);
    const next = has ? fbNotify.filter((x) => x !== m.id) : [...fbNotify, m.id];
    setFbNotify(next);
    try { localStorage.setItem('janala:fb-notify', JSON.stringify(next)); } catch { /* ignore */ }
    if (has) {
      void cancelMatchNotify(m.id);
      toast(bn ? 'রিমাইন্ডার সরানো হয়েছে' : 'Reminder removed');
    } else {
      const kick = Date.parse(m.start);
      const atMs = !Number.isNaN(kick) ? Math.max(Date.now() + 10_000, kick - 5 * 60_000) : 0;
      if (atMs > 0 && isAndroid()) {
        void scheduleMatchNotify(
          m.id,
          `${m.code === 'cricket' ? '🏏' : '⚽'} ${m.home} vs ${m.away}`,
          bn ? `${m.league} · খেলা শুরু হচ্ছে, জানালায় লাইভ দেখুন` : `${m.league} · Kickoff soon — tap to watch live`,
          atMs,
        );
        toast(bn ? 'নোটিফিকেশন সেট হয়েছে — খেলা শুরুর ৫ মিনিট আগে জানাবে' : 'Notification set — alerts 5 min before kickoff');
      } else {
        toast(bn ? 'রিমাইন্ডার সেভ হয়েছে' : 'Reminder saved');
      }
    }
  };
  const refreshFootball = async () => {
    setFbRefreshing(true);
    const [fb, cr] = await Promise.all([directory.football(), directory.cricket()]);
    if (fb.length) setFbMatches(fb);
    if (cr.length) setCrMatches(cr);
    setFbRefreshing(false);
  };
  useEffect(() => {
    for (const m of [...fbMatches, ...crMatches]) {
      if (m.state === 'in' && fbNotify.includes(m.id)) {
        toast(bn ? `এখন লাইভ: ${m.home} vs ${m.away}` : `LIVE now: ${m.home} vs ${m.away}`);
        setFbNotify((prev) => {
          const next = prev.filter((x) => x !== m.id);
          try { localStorage.setItem('janala:fb-notify', JSON.stringify(next)); } catch { /* ignore */ }
          return next;
        });
        break;
      }
    }
  }, [fbMatches, crMatches, fbNotify, bn]);
  // search: typed or spoken (all the recogniser's guesses are tried), across every category
  const [q, setQ] = useState('');
  const [heard, setHeard] = useState<string[]>([]);
  const [listening, setListening] = useState(false);
  // results follow the typing after a short pause: thousands of channels are matched (and the hits
  // checked on the ISP) per search, too much for every key press on a TV
  const [dq, setDq] = useState('');
  useEffect(() => {
    if (!q.trim()) return setDq('');
    if (!dq.trim()) return setDq(q); // first key: at once (nothing shown yet to keep)
    const id = window.setTimeout(() => setDq(q), isTV() ? 220 : 110);
    return () => window.clearTimeout(id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [q]);
  const searching = !!q.trim() || heard.length > 0;
  const favCount = useMemo(() => channels.reduce((n, c) => n + (favSet.has(keyOf(c)) ? 1 : 0), 0), [channels, favSet]);
  const catLabel = (c: string) =>
    c === 'all'
      ? t('allChannels')
      : c === '__fav__'
        ? bn
          ? 'পছন্দের'
          : 'Favourites'
        : liveCatLabel(c, bn);
  const catNum = (c: string) => (c === 'all' ? works.size : c === '__fav__' ? favCount : catCount.get(c)) ?? 0;
  const listOfCat = (id: string) =>
    id === 'all'
      ? channels
      : id === '__fav__'
        ? channels.filter((c) => favSet.has(keyOf(c)))
        : !cats.includes(id)
          ? channels // the category you left has no channels now
          : channels.filter((c) => catsOf(c).includes(id));
  const list = useMemo(
    () =>
      searching
        ? heard.length || dq.trim()
          ? findChannels(channels, heard.length ? heard : [dq])
          : channels // typing just started: keep the list until the pause
        : listOfCat(cat),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [searching, heard, dq, channels, cat, cats, favSet],
  );

  // Background HTTP 200 probe for visible search results: promote working source, hide groups where 0/N sources return 200
  useEffect(() => {
    if (!searching || !list.length) return;
    let alive = true;
    const keysToCheck = list.slice(0, 16).map((c) => keyOf(c));
    void (async () => {
      for (let i = 0; i < keysToCheck.length; i += 4) {
        if (!alive) return;
        const batch = keysToCheck.slice(i, i + 4);
        await Promise.all(
          batch.map(async (k) => {
            const variants = groups.get(k) ?? [];
            if (!variants.length) return;
            for (const v of variants.slice(0, 4)) {
              if (!alive) return;
              if (await probeChannelActive(v)) {
                if (!alive) return;
                setLivePick((prev) => (prev[k]?.id === v.id ? prev : { ...prev, [k]: v }));
                return;
              }
            }
            if (!alive) return;
            // no answer while this line is down says nothing about the channel
            if (!(await lineWorks())) return forgetProbes(variants);
            if (!alive) return;
            setDeadKeys((prev) => {
              if (prev.has(k)) return prev;
              const next = new Set(prev);
              next.add(k);
              return next;
            });
          }),
        );
      }
    })();
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dq, heard, searching, groups]);
  const speak = async () => {
    if (listening) return;
    setListening(true);
    try {
      const alts = await listenAll((p) => setQ(p));
      if (alts.length) {
        setQ(alts[0]);
        setHeard(alts);
        const hit = findChannels(channels, alts)[0];
        if (hit && isTV()) tune(hit); // TV: saying a channel's name plays it
      }
    } catch {
      toast(t('voiceUnavailable'), 'err');
    } finally {
      setListening(false);
    }
  };
  const searchBar = (big: boolean) => (
    <div className={`flex items-center gap-2 ${big ? 'mb-3' : 'mb-3 mt-1'}`}>
      {/* the remote reaches the search box (a bare input was skipped: ↑ from the categories jumped to Favourite) */}
      <FocusWrap focusKey="LIVE_SEARCH" className="min-w-0 flex-1 rounded-full">
      <label className={`flex w-full min-w-0 items-center gap-2 rounded-full bg-white/10 px-4 ring-1 ring-white/10 focus-within:ring-2 focus-within:ring-white/60 ${big ? 'h-12 text-lg' : 'h-11 text-sm'}`}>
        <SearchIcon className="h-4 w-4 shrink-0 opacity-60" />
        <input
          value={q}
          onChange={(e) => (setQ(e.target.value), setHeard([]))}
          placeholder={listening ? 'Listening… say a channel name' : 'Search channels (any spelling, English or বাংলা)'}
          className="min-w-0 flex-1 bg-transparent outline-none placeholder:text-white/40"
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              // Enter right after typing: match the box as it is now, not the last paused search
              const hit = heard.length ? list[0] : findChannels(channels, [q])[0];
              if (hit) pickRef.current(hit);
            } else if (e.key === 'Escape') (setQ(''), setHeard([]));
            // ↑ ↓ and RETURN leave the box (Samsung: the box kept every key, so RETURN never left Live TV)
            if (e.key === 'ArrowUp' || e.key === 'ArrowDown' || e.keyCode === 10009 || e.keyCode === 461) {
              e.currentTarget.blur();
              return;
            }
            e.stopPropagation();
          }}
        />
        {searching && (
          <button type="button" aria-label="Clear search" onClick={() => (setQ(''), setHeard([]))} className="grid h-7 w-7 place-items-center rounded-full opacity-70 hover:bg-white/10">
            <X className="h-4 w-4" />
          </button>
        )}
      </label>
      </FocusWrap>
      {voiceSupported() && (
        <F onPress={speak} className={`grid shrink-0 place-items-center rounded-full ${big ? 'h-12 w-12' : 'h-11 w-11'} ${listening ? 'animate-pulse bg-brand text-white' : 'bg-white/10 text-white'} [&.is-focused]:bg-white [&.is-focused]:text-black`}>
          <Mic className="h-5 w-5" />
        </F>
      )}
    </div>
  );

  const tune = async (c: Channel, alt = 0, again = false) => {
    const key = keyOf(c);
    const pick = groups.get(key)?.[alt] ?? c;
    const n = attempt.current.n + 1;
    attempt.current = { key, alt, again, n };
    setDown(false);
    setMuted(false);
    setCur(pick);
    setBanner(true);
    clearTimeout(bannerTimer.current);
    bannerTimer.current = window.setTimeout(() => setBanner(false), 4000);
    try {
      localStorage.setItem('janala:live-last', keyOf(pick));
    } catch {
      /* no storage */
    }
    // session tokens on LiveTV panels last minutes → always ask the panel right before playing
    const src = await freshChannelUrl(pick);
    if (attempt.current.n !== n) return; // viewer already switched to something else
    // PC app: a player chosen in Settings (VLC, PotPlayer …) plays the channel; the page stays as it is
    if (pcPlayerChosen()) {
      const r = await playInPcPlayer({ url: src, title: pick.name });
      if (attempt.current.n !== n) return;
      if (r.ok) {
        setPlay(null);
        toast(bn ? `${pick.name} — ${r.name}-এ খোলা হয়েছে` : `${pick.name} — opened in ${r.name}`);
        return;
      }
      toast(r.reason === 'missing' ? (bn ? 'Settings-এ বাছা প্লেয়ারটা এই কম্পিউটারে নেই — জানালাতেই চলছে' : 'The player chosen in Settings is not on this computer — playing in Janala') : bn ? 'প্লেয়ারটা চালু হলো না — জানালাতেই চলছে' : 'That player did not start — playing in Janala', 'err');
    }
    setPlay({ src, n });
  };

  // the lists the full-screen player offers: the one on the page first, then Favourites and All
  const groupsRef = useRef(groups);
  groupsRef.current = groups;
  const channelsRef = useRef(channels);
  channelsRef.current = channels;
  const sideTabs = () =>
    [
      { id: searching ? 'search' : cat, label: searching ? t('search') : catLabel(cats.includes(cat) ? cat : 'all'), list },
      { id: '__fav__', label: catLabel('__fav__'), list: channels.filter((c) => favSet.has(keyOf(c))) },
      { id: 'all', label: catLabel('all'), list: channels },
    ].filter((x, i, all) => (x.list.length > 0 || x.id === '__fav__') && (i === 0 || searching || x.id !== all[0].id));
  const bigList = (c: Channel): LiveList => {
    const at = new Map(channels.map((x, i) => [keyOf(x), i]));
    return {
      channels: channels.map((x) => ({ key: keyOf(x), name: x.name, urls: (groups.get(keyOf(x)) ?? [x]).slice(0, 4).map((y) => y.url), ...(x.logo ? { logo: x.logo } : {}) })),
      tabs: sideTabs().map((x) => ({ label: x.label, ...(x.id === '__fav__' ? { fav: true as const } : {}), at: x.list.map((y) => at.get(keyOf(y)) ?? -1).filter((i) => i >= 0) })),
      cur: keyOf(c),
    };
  };
  // ⏮ ⏭ in full screen on this page: through the list chosen at the side. The lists stay as they were when full screen
  // began: a channel that turns out to be off air must not move the others while the viewer goes through them.
  const [sideLists, setSideLists] = useState<ReturnType<typeof sideTabs>>([]);
  // …only Favourites follows the hearts pressed in the list
  useEffect(() => {
    setSideLists((l) => l.map((x) => (x.id === '__fav__' ? { ...x, list: channelsRef.current.filter((c) => favSet.has(keyOf(c))) } : x)));
  }, [favSet]);
  const [side, setSide] = useState(false);
  const [sideTab, setSideTab] = useState(0);
  const step = (by: number) => {
    const open = (sideLists[sideTab] ?? sideLists[0])?.list ?? [];
    const l = open.length ? open : (sideLists[sideLists.length - 1]?.list ?? []); // no favourites yet: through all
    if (!l.length || !cur) return;
    const i = l.findIndex((c) => keyOf(c) === keyOf(cur));
    void tune(l[i < 0 ? 0 : (i + by + l.length) % l.length]);
    pokeChrome();
  };
  useEffect(() => {
    setSide(false);
    setSideTab(0);
    setSideLists(full || pcFull ? sideTabs() : []);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [full, pcFull]);

  useEffect(() => {
    if (cur && play && !down) {
      setLiveActivity({ kind: 'live', title: cur.name, sub: cur.category || '' });
    } else if (!cur) {
      clearLiveActivity();
    }
  }, [cur, play, down]);
  useEffect(() => () => clearLiveActivity(), []);

  /**
   * Phone: a channel plays small at the top first; the big player (libVLC, turns sideways) opens only when asked: the
   * full-screen button, a double tap, or a second tap on the channel. Closing it goes back to the small picture.
   */
  const bigFailed = useRef(false); // the big player couldn't play it either
  const bigOnly = useRef(new Set<string>()); // channels the small player couldn't show
  const cameBack = useRef(''); // the channel the viewer left full screen with: it never goes back there by itself
  const openFull = async (first: Channel, alt = 0) => {
    let c = first; // the viewer can move to other channels inside the big player
    const key = keyOf(c);
    let copies = groups.get(key) ?? [c];
    let tries = new CopyTries(copies.length, alt);
    let off = false; // the big player shows "not playing right now" for this channel
    const pick = copies[alt] ?? c;
    const n = attempt.current.n + 1;
    attempt.current = { key, alt, again: false, n };
    bigFailed.current = false;
    cameBack.current = '';
    setDown(false);
    setCur(pick);
    setPlay(null); // only one picture and one sound
    const src = await quickUrl(pick, 60_000);
    if (attempt.current.n !== n) return;
    setLiveActivity({ kind: 'live', title: c.name, sub: c.category || '', native: true });
    const r = await playNativeLive(
      { url: src, title: c.name, engine: 'vlc', lang: bn ? 'bn' : 'en', liveAlt: tries.more && alt < OLD_REOPENS, live: bigList(c) },
      async (k, failed, watchedMs) => {
        const to = groupsRef.current.get(k);
        if (attempt.current.n !== n) return null;
        calmHealth();
        if (failed) {
          if (failed.why === 'slow' || !failed.playedMs) void reportCopyFailed(copies[alt] ?? c, failed.why === 'slow');
          // this copy failed: the next one, in the open player (closing and opening it for each looked like a restart loop)
          const at = tries.next(failed.why, failed.playedMs);
          if (at !== null && copies[at]) {
            alt = at;
            return { url: await quickUrl(copies[at], 0), liveAlt: tries.more };
          }
          if (failed.why !== 'slow') {
            off = true;
            void reportChannelFailed(copies);
            channelResult(false);
          }
          return null;
        }
        if (watchedMs >= PLAYED_MS) channelPlayed(copies[alt] ?? c);
        if (!to?.length) return null;
        c = channelsRef.current.find((x) => keyOf(x) === k) ?? to[0];
        setLiveActivity({ kind: 'live', title: c.name, sub: c.category || '', native: true });
        copies = to;
        alt = 0;
        off = false;
        tries = new CopyTries(to.length);
        return { url: await quickUrl(to[0], 60_000), liveAlt: tries.more };
      },
      keepFav,
    );
    if (attempt.current.n !== n) return;
    if (r === null) {
      // no big player on this phone: the small one fills the screen
      setPlay({ src, n });
      return enterFull(true);
    }
    // the player could not reach this page for the new channel's address: open it from here
    const asked = r.reason?.startsWith('channel:') && channelsRef.current.find((x) => keyOf(x) === r.reason.slice(8));
    if (asked) return void openFull(asked);
    if (off) {
      // the viewer already read that it doesn't play, and came back
      if (liveFullFirst()) return closePreview();
      attempt.current = { key: keyOf(c), alt, again: false, n: n + 1 };
      setCur(c);
      bigFailed.current = true;
      return setDown(true);
    }
    if (r.reason?.startsWith('error') || r.reason === 'ended') {
      // apps before 0.40 close the player when a copy fails: the next server's copy opens it again, a few times at most
      if (copies.length > alt + 1 && alt < OLD_REOPENS) return void openFull(c, alt + 1);
      void reportChannelFailed(copies);
      channelResult(false);
      bigFailed.current = true;
      return setDown(true);
    }
    if (r.reason === 'sleep') return closePreview();
    channelResult(true);
    if (r.position >= PLAYED_MS) channelPlayed(copies[alt] ?? c);
    if (liveFullFirst()) return closePreview();
    // the small player can't show this one: opening it again would only send the viewer back to full screen
    if (bigOnly.current.has(keyOf(c))) {
      attempt.current = { key: keyOf(c), alt, again: false, n: n + 1 };
      setCur(c);
      return setDown(true);
    }
    cameBack.current = keyOf(c);
    void tune(c, alt);
  };
  /** a channel's address right before playing: a panel that is slow to answer must not hold the player up */
  const quickUrl = (c: Channel, maxAgeMs: number) =>
    Promise.race([freshChannelUrl(c, maxAgeMs), new Promise<string>((r) => window.setTimeout(() => r(c.url), 4000))]);
  const closePreview = () => {
    attempt.current = { key: '', alt: 0, again: false, n: attempt.current.n + 1 };
    clearLiveActivity();
    exitFull();
    setPlay(null);
    setDown(false);
    setCur(null);
  };
  // sleep timer: a TV or PC leaves Live TV (this page would start a channel by itself again), a phone closes its small player
  const sleepRef = useRef(() => {});
  sleepRef.current = () => {
    closePreview();
    if (!androidPhone) nav('/', { replace: true });
  };
  useEffect(() => (play ? whenSleep(() => sleepRef.current()) : undefined), [!!play]);
  useEffect(() => () => void attempt.current.n++, []); // the page is left: nothing starts any more

  // a stream that fails: once more with a fresh session, then the same channel on the next server, then "off air"
  const onStreamError = () => {
    const a = attempt.current;
    if (!cur || keyOf(cur) !== a.key || playRef.current?.n !== a.n) return; // already on the next try
    if (!a.again && !androidPhone) return void tune(cur, a.alt, true);
    const more = (groups.get(a.key)?.length ?? 0) > a.alt + 1;
    // (the phone's small player can play fewer kinds of video: a failure there says nothing about the channel)
    if (!androidPhone && !guard.current.shown) void reportCopyFailed(cur, false);
    // phone: the big player shows kinds of video the small one can't. After two copies it takes over by itself.
    if (androidPhone && !fullRef.current && !document.hidden && (a.alt > 0 || !more)) {
      bigOnly.current.add(a.key);
      // it was just closed there: opening it again by itself went full screen, small, full screen (#173). A button does it.
      if (cameBack.current === a.key) return setDown(true);
      return void openFull(cur);
    }
    if (more) return void tune(cur, a.alt + 1);
    // every copy failed: check them once more, and hide them on this internet if they really don't answer
    const checked = reportChannelFailed(groups.get(a.key) ?? [cur]);
    channelResult(false);
    // (phone: the big player can play more kinds of video than the small one, so the channel stays in the list)
    if (!androidPhone)
      void checked.then((sure) => {
        if (!sure) return; // this line may be down
        setDeadKeys((prev) => {
          if (prev.has(a.key)) return prev;
          const next = new Set(prev);
          next.add(a.key);
          return next;
        });
      });
    setDown(true);
  };

  // a channel that opens but keeps stalling: the same channel from the next server, each copy once
  const guard = useRef(new StallGuard());
  // the picture moves but no sound was ever decoded: some channels use sound that only the big player knows
  const [silent, setSilent] = useState(false);
  const onStall = () => {
    const a = attempt.current;
    if (!guard.current.shown) return onStreamError(); // never started
    if (cur && keyOf(cur) === a.key && (groups.get(a.key)?.length ?? 0) > a.alt + 1) void tune(cur, a.alt + 1);
  };
  const onStallRef = useRef(onStall);
  onStallRef.current = onStall;
  useEffect(() => {
    if (!play || down) return;
    const release = holdHealth(); // background checks wait while a channel plays
    const g = guard.current;
    // another server has this channel too: don't wait so long for one that doesn't start
    g.opened(Date.now(), !!cur && (groups.get(keyOf(cur))?.length ?? 0) > attempt.current.alt + 1);
    setSilent(false);
    let at = -1;
    let moving = 0;
    const id = window.setInterval(() => {
      const now = Date.now();
      const v = video.current; // Samsung's own player reports its stops itself (onBuffering)
      if (document.hidden || v?.paused) return g.idle(now);
      if (v) {
        if (v.currentTime > 0 && v.currentTime !== at) g.moved();
        else {
          g.stopped(now);
          calmHealth(); // the check keeps off the line until the picture moves again
        }
        if (androidPhone && v.currentTime > 0 && v.currentTime !== at && ++moving === 5) {
          const d = v as unknown as { webkitAudioDecodedByteCount?: number; webkitVideoDecodedByteCount?: number };
          if (d.webkitAudioDecodedByteCount === 0 && d.webkitVideoDecodedByteCount) setSilent(true);
        }
        at = v.currentTime;
      }
      if (!g.bad(now)) return;
      clearInterval(id); // decided once per copy
      onStallRef.current();
    }, 1000);
    return () => {
      clearInterval(id);
      release();
    };
  }, [play?.n, down]);
  // phone: no sound from a picture nobody sees (another app, screen off)
  useEffect(() => {
    if (!androidPhone) return;
    const on = () => (document.hidden ? video.current?.pause() : void video.current?.play().catch(() => {}));
    document.addEventListener('visibilitychange', on);
    return () => document.removeEventListener('visibilitychange', on);
  }, [androidPhone]);
  const onAvBuffering = (on: boolean) => (on ? (guard.current.stopped(Date.now()), calmHealth()) : (guard.current.moved(), channelResult(true)));

  useEffect(() => {
    if (cur || !list[0]) return;
    try {
      const pending = sessionStorage.getItem('janala:live-match');
      if (pending) {
        sessionStorage.removeItem('janala:live-match');
        const m = JSON.parse(pending) as FootballMatch;
        void watchMatch(m);
        return;
      }
    } catch {
      /* ignore */
    }
    if (isAndroid() && !isTV()) return;
    if (pcPlayerChosen()) return; // PC player chosen: nothing opens until a channel is picked
    let last: string | null = null;
    try {
      last = localStorage.getItem('janala:live-last');
    } catch {
      /* no storage */
    }
    tune(list.find((c) => keyOf(c) === last) ?? list[0]);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [list.length]);

  // remote CH+/CH- keys
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (!cur || !list.length) return;
      const i = list.findIndex((c) => keyOf(c) === keyOf(cur));
      if (e.keyCode === 427 || e.key === 'ChannelUp' || e.key === 'PageUp') tune(list[(i + 1) % list.length]);
      else if (e.keyCode === 428 || e.key === 'ChannelDown' || e.key === 'PageDown') tune(list[(i - 1 + list.length) % list.length]);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  });

  // ── TV: full-screen picture, channels on top over a see-through bar ──────────────────────
  const tv = isTV();
  const [ui, setUi] = useState(true);
  const uiRef = useRef(true);
  uiRef.current = ui;
  const hideTimer = useRef<number>();
  const catTimer = useRef<number>();
  const showUi = () => {
    setUi(true);
    clearTimeout(hideTimer.current);
    hideTimer.current = window.setTimeout(() => setUi(false), 6000);
  };
  useEffect(() => {
    if (!tv) return;
    showUi();
    // the remote: bar hidden → ↑ ↓ CH+ CH− change the channel at once, with this category's channels at the side,
    // ← → show that list and then change its category, OK shows the bar; bar shown → move around it;
    // RETURN with the bar or the list shown just hides it (a second RETURN leaves Live TV)
    const onKey = (e: KeyboardEvent) => {
      if (document.querySelector('.jl-modal')) return; // a pop-up is open: the remote is there
      const back = e.keyCode === 10009 || e.keyCode === 461 || e.key === 'Escape' || e.key === 'Backspace';
      const left = e.key === 'ArrowLeft' || e.keyCode === 37;
      const right = e.key === 'ArrowRight' || e.keyCode === 39;
      const up = e.key === 'ArrowUp' || e.keyCode === 38 || e.keyCode === 428 || e.key === 'ChannelDown' || e.key === 'PageDown';
      const below = e.key === 'ArrowDown' || e.keyCode === 40 || e.keyCode === 427 || e.key === 'ChannelUp' || e.key === 'PageUp';
      const ok = e.key === 'Enter' || e.keyCode === 13;
      const side = sideRef.current;
      // Live TV covers the whole screen: the side menu behind it must never take the remote
      // (it only comes back after RETURN leaves Live TV)
      if (!back && document.querySelector('nav .is-focused')) {
        e.preventDefault();
        e.stopPropagation();
        const c = curRef.current;
        if (c) setFocus('CH:' + keyOf(c));
        showUi();
        return;
      }
      if (!uiRef.current) {
        if (back && !side?.isOpen()) return; // let the app go back
        e.preventDefault();
        e.stopPropagation();
        if (back) return side?.close();
        if (side && curRef.current) {
          if (up || below) return side.move(below ? 1 : -1);
          if (left || right) return side.tab(right ? 1 : -1);
          if (ok && side.isOpen()) return side.ok();
        }
        side?.close();
        showUi();
        return;
      }
      if (back) {
        e.preventDefault();
        e.stopPropagation();
        clearTimeout(hideTimer.current);
        setUi(false);
        return;
      }
      showUi();
    };
    document.addEventListener('keydown', onKey, true);
    // Android TV: Back comes from the system, not as a key
    const freeBack = guardBack(() => !!sideRef.current?.isOpen() && (sideRef.current.close(), true));
    return () => {
      freeBack();
      document.removeEventListener('keydown', onKey, true);
      clearTimeout(hideTimer.current);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tv]);
  const sideRef = useRef<TvSideListHandle>(null);
  const curRef = useRef(cur);
  curRef.current = cur;
  // phone: a tap on the channel that is already playing opens the big player
  const pickRef = useRef<(c: Channel) => void>(() => {});
  pickRef.current = (c) => {
    if (androidPhone && cur && !down && keyOf(cur) === keyOf(c)) return void openFull(cur, attempt.current.alt);
    if (androidPhone && (liveFullFirst() || bigOnly.current.has(keyOf(c)))) return void openFull(c);
    cameBack.current = '';
    void tune(c);
  };
  const pickTile = useCallback((c: Channel) => pickRef.current(c), []);
  // thousands of tiles at once made phones crawl: the next ones are drawn when the end of the list comes near
  const [shownN, setShownN] = useState(typeof IntersectionObserver === 'undefined' ? Infinity : STEP);
  useEffect(() => {
    if (typeof IntersectionObserver !== 'undefined') setShownN(STEP);
  }, [cat, dq, heard]);
  const moreWatch = useRef<IntersectionObserver>();
  const more = useCallback((el: HTMLDivElement | null) => {
    moreWatch.current?.disconnect();
    if (!el) return;
    moreWatch.current = new IntersectionObserver((es) => es.some((e) => e.isIntersecting) && setShownN((n) => n + STEP), { rootMargin: '1500px' });
    moreWatch.current.observe(el);
  }, []);
  // when the bar appears, the remote starts on the channel that is playing
  // (also once the first channel is ready: opening Live TV from the menu leaves the cursor there)
  const curKey = cur ? keyOf(cur) : '';
  const placed = useRef(false);
  useEffect(() => {
    if (!tv || !cur) return;
    if (ui || !placed.current) {
      placed.current = true;
      setTimeout(() => setFocus('CH:' + keyOf(cur)), 0);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ui, !!curKey]);

  if (!channels.length)
    return (
      <Empty
        icon={<Radio className="h-8 w-8" />}
        title={t('emptyTitle')}
        sub={t('emptySub')}
        action={
          <Button autoFocus onPress={() => nav('/servers')}>
            {t('addServer')}
          </Button>
        }
      />
    );

  // Samsung: the TV's own player (smooth, hardware); everyone else: the page's <video>
  const useAv = tv && !!avplay();
  if (tv)
    return (
      <div className={`avplay-host fixed inset-0 z-50 ${useAv ? 'bg-transparent' : 'bg-black'}`}>
        {play && !down && useAv && <AvVideo key={play.n} src={play.src} onError={onStreamError} onBuffering={onAvBuffering} />}
        {play && !down && !useAv && (
          <Video
            key={play.n}
            ref={video}
            src={play.src}
            hls
            className="h-full w-full object-contain"
            onError={onStreamError}
            onMuted={() => setMuted(true)}
            onPlaying={() => (setMuted(!!video.current?.muted), setLive(true), channelResult(true), cur && channelPlayed(cur))}
          />
        )}
        {play && !down && !useAv && !live && (
          <div className="pointer-events-none absolute inset-0 grid place-items-center">
            <LoaderRing />
          </div>
        )}
        {down && (
          <div className="absolute inset-0 grid place-items-center p-6 text-center text-xl text-white/70">
            <div>
              <Radio className="mx-auto mb-3 h-12 w-12 opacity-60" />
              {t('offAir')}
            </div>
          </div>
        )}
        {!ui && banner && cur && (
          <div key={keyOf(cur)} className="absolute left-10 top-8 flex items-center gap-4 rounded-2xl bg-black/70 px-5 py-3">
            <div className="flex h-14 w-24 items-center justify-center overflow-hidden rounded-xl bg-white">
              <ChannelLogo c={cur} />
            </div>
            <span className="text-2xl font-bold">{cur.name}</span>
          </div>
        )}
        <TvSideList
          ref={sideRef}
          tabs={cats}
          tab={searching ? 'search' : cats.includes(cat) ? cat : 'all'}
          listOf={(id) => (id === 'search' ? list : listOfCat(id))}
          label={(id) => (id === 'search' ? t('search') : catLabel(id))}
          cur={cur ? keyOf(cur) : ''}
          keyOf={keyOf}
          logo={(c) => <ChannelLogo c={c} />}
          isFav={isFav}
          onPick={(c, id) => {
            // the category the channel was picked in is the one the viewer is in now
            if (id !== 'search') {
              if (searching) (setQ(''), setHeard([]));
              if (id !== cat) setCat(id);
            }
            void tune(c);
          }}
          bn={bn}
        />
        <Zone trap className={`absolute inset-x-0 bottom-0 bg-gradient-to-t from-black/95 via-black/70 to-transparent px-10 pb-8 pt-20 ${ui ? '' : 'hidden'}`}>
          {cur && (
            <div className="mb-4 flex items-center gap-3 text-lg font-semibold">
              <span className="h-2.5 w-2.5 rounded-full bg-brand" /> LIVE · {cur.name}
              <F
                onPress={() => toggleFav(cur)}
                className={`ml-2 inline-flex items-center gap-1.5 rounded-full px-3.5 py-1 text-sm font-bold ${
                  favSet.has(keyOf(cur)) ? 'bg-rose-600 text-white' : 'bg-white/15 text-white/85'
                } [&.is-focused]:bg-brand [&.is-focused]:text-white [&.is-focused]:shadow-[0_0_0_3px_#fff]`}
              >
                <Heart className={`h-4 w-4 ${favSet.has(keyOf(cur)) ? 'fill-current' : ''}`} />
                {favSet.has(keyOf(cur)) ? (bn ? 'পছন্দের' : 'Favourited') : bn ? 'পছন্দ করুন' : 'Favourite'}
              </F>
              <SleepButton bn={bn} menuAt="bottom-full left-0 mb-2" className="ml-3" onOpen={(open) => (open ? clearTimeout(hideTimer.current) : showUi())} />
            </div>
          )}
          {/* categories: moving onto one opens it straight away (one clear red style: where the
              remote is = the category you see) */}
          <Zone className="w-[min(46rem,100%)]">{searchBar(true)}</Zone>
          <Zone className="no-scrollbar flex overflow-x-auto pb-1.5 pt-4">
            {cats.map((c) => (
              <F
                key={c}
                onPress={() => setCat(c)}
                onFocused={() => {
                  clearTimeout(catTimer.current);
                  catTimer.current = window.setTimeout(() => setCat(c), 250);
                }}
                className={`relative mr-6 shrink-0 scroll-mx-6 whitespace-nowrap rounded-full px-5 py-2 text-lg font-bold ${
                  c === cat ? 'bg-white/20 text-white ring-2 ring-inset ring-white/60' : 'bg-black/60 text-white/80'
                } [&.is-focused]:bg-brand [&.is-focused]:text-white [&.is-focused]:shadow-[0_0_0_3px_#fff]`}
              >
                <LiveCatChip id={c} label={catLabel(c)} count={catNum(c)} bn={bn} big />
              </F>
            ))}
          </Zone>
          {/* channels: all the same size (plain margins and fixed widths — old Samsung TVs have no
              flex gap); the one the remote is on stays in the middle; the playing one says LIVE */}
          <Zone className="mt-2">
            <div data-center className="no-scrollbar flex overflow-x-auto py-2">
              {/* spacers (not padding: old engines drop a scroller's right padding) so the first
                  and last channels can sit in the middle too */}
              <div className="shrink-0" style={{ width: '40%', minWidth: '40%' }} />
              {list.map((c) => {
                const on = !!cur && keyOf(cur) === keyOf(c);
                return (
                  <F
                    key={c.serverId + c.id}
                    focusKey={'CH:' + keyOf(c)}
                    onPress={() => (tune(c), showUi())}
                    className="jl-chtile relative mr-3 shrink-0 overflow-hidden rounded-xl bg-black/55 p-1.5 text-left"
                    style={{ width: '9rem', minWidth: '9rem', maxWidth: '9rem' }}
                  >
                    <div className="relative flex h-[4.5rem] w-full items-center justify-center overflow-hidden rounded-lg bg-white">
                      <ChannelLogo c={c} />
                      {on && (
                        <span className="absolute left-1 top-1 flex items-center rounded bg-brand px-1.5 py-0.5 text-[0.625rem] font-black leading-none text-white">
                          <span className="mr-1 inline-block h-1.5 w-1.5 rounded-full bg-white" />
                          LIVE
                        </span>
                      )}
                    </div>
                    <div className="mt-1.5 truncate px-0.5 text-center text-sm font-bold text-white" style={{ maxWidth: '100%' }}>
                      {c.name}
                    </div>
                  </F>
                );
              })}
              <div className="shrink-0" style={{ width: '40%', minWidth: '40%' }} />
            </div>
          </Zone>
          <p className="mt-3 text-sm text-white/50">
            ← → {t('liveHintTv')} · {bn ? 'লুকানো থাকলে শুধু ↑ ↓ চাপলেই চ্যানেল বদলায়' : 'while hidden, just ↑ ↓ changes the channel'}
          </p>
        </Zone>
        {muted && !down && (
          <Button
            variant="glass"
            icon={<VolumeX className="h-5 w-5" />}
            onPress={() => {
              if (video.current) video.current.muted = false;
              setMuted(false);
            }}
            className="absolute right-10 top-8"
          >
            {t('tapSound')}
          </Button>
        )}
      </div>
    );

  return (
    <div className="px-4 pb-10 pt-4 md:px-12 md:pt-8">
      {/* gone while a channel plays: the small player then sits at the very top and stays exactly there while the list scrolls */}
      {androidPhone && !cur && (
        <div className="mb-3 flex items-center justify-between">
          <h1 className="text-2xl font-black tracking-tight">{t('live')}</h1>
          <span className="text-xs font-semibold text-white/50">{works.size > 0 && (bn ? `${bnNum(works.size)} চ্যানেল` : `${works.size} channels`)}</span>
        </div>
      )}
      {/* the small player; on phones only once a channel is picked (full screen = the libVLC player) */}
      {(!androidPhone || cur) && (
      <div
        className={`sticky top-0 ${full ? 'z-[90]' : 'z-30'} -mx-4 grid gap-6 bg-ink-950 px-4 pb-3 pt-1 ${androidPhone ? '-mt-4 md:-mt-8 lg:mt-0' : ''} md:-mx-12 md:px-12 lg:static lg:mx-0 lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] lg:bg-transparent lg:px-0 lg:pb-0 lg:pt-0`}
      >
        <div
          ref={box}
          className={full ? 'fixed inset-0 z-[80] flex items-center justify-center bg-black' : 'relative aspect-video w-full overflow-hidden rounded-2xl bg-black shadow-2xl ring-1 ring-white/10'}
          onClick={pokeChrome}
          onMouseMove={pokeChrome}
          onMouseLeave={hideChromeNow}
          onTouchStart={pokeChrome}
          onDoubleClick={androidPhone ? () => !full && cur && void openFull(cur, attempt.current.alt) : () => (document.fullscreenElement ? exitFull() : enterFull(false))}
        >
          {play && !down && (
            <Video
              key={play.n}
              ref={video}
              src={play.src}
              hls
              viaApp={androidPhone}
              className={`h-full w-full ${full && fill ? 'object-fill' : 'object-contain'}`}
              onError={onStreamError}
              onMuted={() => setMuted(true)}
              onPlaying={() => (setMuted(!!video.current?.muted), setLive(true), channelResult(true), cur && channelPlayed(cur))}
            />
          )}
          {(play || androidPhone) && !down && !(play && live) && (
            <div className="pointer-events-none absolute inset-0 grid place-items-center">
              <LoaderRing size={64} />
            </div>
          )}
          {down && (
            <div className="absolute inset-0 grid place-items-center p-6 text-center text-white/70">
              <div className="flex flex-col items-center gap-3">
                <Radio className="h-10 w-10 opacity-60" />
                <div>{androidPhone && !bigFailed.current ? (bn ? 'ছোট প্লেয়ারে চ্যানেলটা চলছে না' : 'This channel does not play in the small player') : t('offAir')}</div>
                {androidPhone && cur && (
                  <Button
                    variant="glass"
                    onPress={() => void openFull(cur)}
                  >
                    {bigFailed.current ? (bn ? 'আবার চেষ্টা করুন' : 'Try again') : bn ? 'ফুল স্ক্রিনে চালান' : 'Play in full screen'}
                  </Button>
                )}
              </div>
            </div>
          )}
          {muted && !down && (
            <Button
              variant="glass"
              icon={<VolumeX className="h-5 w-5" />}
              onPress={() => {
                if (video.current) video.current.muted = false;
                setMuted(false);
              }}
              className="absolute bottom-3 left-3"
            >
              {t('tapSound')}
            </Button>
          )}
          {silent && !muted && !down && !full && cur && (
            <Button variant="glass" icon={<VolumeX className="h-5 w-5" />} onPress={() => void openFull(cur, attempt.current.alt)} className="absolute bottom-3 left-3">
              {bn ? 'শব্দ পেতে ফুল স্ক্রিন' : 'Full screen for sound'}
            </Button>
          )}
          {androidPhone && !full && cur && (
            <button
              type="button"
              aria-label="Close"
              onClick={(e) => (e.stopPropagation(), closePreview())}
              className={`absolute right-2 top-2 grid h-11 w-11 place-items-center rounded-full bg-black/50 text-white transition active:scale-90 ${miniButtons ? 'opacity-100' : 'pointer-events-none opacity-0'}`}
            >
              <X className="h-5 w-5" />
            </button>
          )}
          {!useAv && !full && !pcFull && (
            <div className={`absolute bottom-3 right-16 transition-opacity ${chrome ? 'opacity-100' : 'pointer-events-none opacity-0'}`}>
              <VolumeControl videoRef={video} compact onInteract={pokeChrome} />
            </div>
          )}
          <button
            type="button"
            aria-label={full || pcFull ? 'Exit full screen' : 'Full screen'}
            title={full || pcFull ? 'Exit full screen (F / Esc)' : 'Full screen (F or double-click the picture)'}
            onClick={(e) => {
              e.stopPropagation();
              if (full || pcFull) exitFull();
              else if (androidPhone && cur) void openFull(cur, attempt.current.alt);
              else enterFull(true);
            }}
            className={`absolute bottom-3 right-3 grid h-11 w-11 place-items-center rounded-full bg-black/40 text-white/90 backdrop-blur-sm transition active:scale-90 ${full ? 'hidden' : (androidPhone ? miniButtons : chrome) ? 'opacity-100' : 'pointer-events-none opacity-0'}`}
            style={
              full
                ? {
                    bottom: 'max(12px, env(safe-area-inset-bottom))',
                    right: 'max(12px, env(safe-area-inset-right))',
                  }
                : undefined
            }
          >
            {pcFull ? <Minimize2 className="h-5 w-5" /> : <Maximize2 className="h-5 w-5" />}
          </button>
          {pcFull && cur && (chrome || banner) && (
            <div className="pointer-events-none absolute left-5 top-5 max-w-[50%] truncate rounded-xl bg-black/60 px-4 py-2 text-lg font-bold">{cur.name}</div>
          )}
          {(full || pcFull) && side && cur && (
            <LiveSideList
              tabs={sideLists}
              tab={sideTab}
              onTab={setSideTab}
              cur={keyOf(cur)}
              keyOf={keyOf}
              logo={(c) => <ChannelLogo c={c} />}
              onPick={(c) => void tune(c)}
              onClose={() => setSide(false)}
              isFav={isFav}
              onFav={toggleFav}
              bn={bn}
            />
          )}
          {/* full screen: a top bar like Janala Next — back (leave full screen) + channel on the left,
              "whole picture / fill the screen" on the right */}
          {full && (
            <div
              className={`absolute inset-x-0 top-0 flex items-center gap-2 bg-gradient-to-b from-black/70 to-transparent pb-8 transition-opacity ${chrome ? 'opacity-100' : 'pointer-events-none opacity-0'}`}
              style={{ paddingTop: 'max(10px, env(safe-area-inset-top))', paddingLeft: 'max(10px, env(safe-area-inset-left))', paddingRight: 'max(10px, env(safe-area-inset-right))' }}
            >
              <button
                type="button"
                aria-label="Exit full screen"
                onClick={(e) => {
                  e.stopPropagation();
                  exitFull();
                }}
                className="grid h-11 w-11 shrink-0 place-items-center rounded-full text-white transition active:scale-90 active:bg-white/15"
              >
                <ArrowLeft className="h-6 w-6" />
              </button>
              <span className="min-w-0 flex-1 truncate text-base font-semibold text-white">{cur?.name}</span>
            </div>
          )}
          {/* sleep timer (an Android phone has it in the big player) */}
          {(!androidPhone || full) && cur && (
            <div
              className={`absolute right-3 top-3 z-10 transition-opacity ${chrome || sleepMenu ? 'opacity-100' : 'pointer-events-none opacity-0'}`}
              style={full ? { top: 'max(10px, env(safe-area-inset-top))', right: 'max(12px, env(safe-area-inset-right))' } : undefined}
            >
              <SleepButton bn={bn} onOpen={setSleepMenu} />
            </div>
          )}
          {/* full screen, bottom row: channel buttons in the middle, volume and "whole picture / fill" at the right. One grid,
              so nothing can cover anything at any width or text size: what doesn't fit is left out (the words, then the volume;
              Android has volume keys). */}
          {(full || pcFull) && (
            <div
              data-live-bar
              className={`absolute inset-x-0 bottom-0 grid grid-cols-[1fr_auto_1fr] items-center gap-2 transition-opacity ${chrome ? 'opacity-100' : 'pointer-events-none opacity-0'}`}
              style={{
                paddingBottom: 'max(12px, env(safe-area-inset-bottom))',
                paddingLeft: 'max(12px, env(safe-area-inset-left))',
                paddingRight: pcFull ? 64 : 'max(12px, env(safe-area-inset-right))', // PC: the "leave full screen" button sits there
              }}
            >
              <span />
              <div className="flex shrink-0 items-center">
                {!side &&
                cur &&
                (
                  [
                    [bn ? 'আগের চ্যানেল' : 'Previous channel', <SkipBack key="p" className="h-5 w-5" />, () => step(-1)],
                    [bn ? 'পরের চ্যানেল' : 'Next channel', <SkipForward key="n" className="h-5 w-5" />, () => step(1)],
                  ] as const
                ).map(([label, icon, go]) => (
                  <button
                    key={label}
                    type="button"
                    aria-label={label}
                    title={label}
                    onClick={(e) => (e.stopPropagation(), go())}
                    onDoubleClick={(e) => e.stopPropagation()}
                    className="mx-1.5 grid h-11 w-11 place-items-center rounded-full bg-black/45 text-white backdrop-blur-sm transition hover:bg-white/20 active:scale-90"
                  >
                    {icon}
                  </button>
                ))}
              </div>
              <div className="flex shrink-0 items-center gap-2 justify-self-end">
                {!useAv && !isAndroid() && (
                  <span className="hidden sm:block">
                    <VolumeControl videoRef={video} compact onInteract={pokeChrome} />
                  </span>
                )}
                {full && (
                  <button
                    type="button"
                    aria-label={fill ? 'Show the whole picture' : 'Fill the screen'}
                    onClick={(e) => {
                      e.stopPropagation();
                      toggleFill();
                      pokeChrome();
                    }}
                    className="flex h-10 shrink-0 cursor-pointer items-center gap-2 rounded-full bg-black/45 px-4 text-sm font-semibold text-white backdrop-blur-sm transition hover:bg-white/20 active:scale-95"
                  >
                    <RectangleHorizontal className="h-4 w-4" />
                    <span className="hidden whitespace-nowrap md:inline">{fill ? t('liveFit') : t('liveFill')}</span>
                  </button>
                )}
                {!side && cur && (
                  <button
                    type="button"
                    aria-label={bn ? 'চ্যানেল তালিকা' : 'Channel list'}
                    title={bn ? 'চ্যানেল তালিকা' : 'Channel list'}
                    onClick={(e) => (e.stopPropagation(), setSide(true))}
                    onDoubleClick={(e) => e.stopPropagation()}
                    className="grid h-11 w-11 shrink-0 place-items-center rounded-full bg-black/45 text-white backdrop-blur-sm transition hover:bg-white/20 active:scale-90"
                  >
                    <List className="h-5 w-5" />
                  </button>
                )}
              </div>
            </div>
          )}
        </div>
        <div className="hidden flex-col justify-end gap-3 lg:flex">
          {/* the channel that is playing, its logo and name (the page itself is Live TV already) */}
          {cur ? (
            <>
              <span className="flex items-center gap-2 text-sm font-semibold uppercase tracking-widest text-white/50">
                <span className="h-2.5 w-2.5 animate-pulse rounded-full bg-brand" /> {bn ? 'এখন চলছে' : 'Now playing'}
              </span>
              {realLogo(cur, stamps) && (
                <div className="flex h-16 w-28 items-center justify-center overflow-hidden rounded-xl bg-white">
                  <ChannelLogo c={cur} />
                </div>
              )}
              <h1 className="text-3xl font-black leading-tight md:text-4xl">{cur.name}</h1>
            </>
          ) : (
            <h1 className="text-3xl font-black md:text-4xl">{t('live')}</h1>
          )}
          <p className="text-white/50">
            {t('live')} · {works.size || channels.length} {bn ? 'চ্যানেল' : 'channels'} · CH+ / CH−
          </p>
        </div>
      </div>
      )}
      {!searching && (
      <Zone className="no-scrollbar -mx-4 mt-1 flex gap-[1.1rem] overflow-x-auto px-4 pb-1 pt-3 md:mx-0 md:mt-4 md:pl-1 md:pr-4">
        {cats.map((c) => (
          <Chip key={c} className="relative shrink-0 scroll-mx-5" active={c === cat} onPress={() => setCat(c)}>
            <LiveCatChip id={c} label={catLabel(c)} count={catNum(c)} bn={bn} />
          </Chip>
        ))}
      </Zone>
      )}
      <LiveCheckStrip bn={bn} works={works.size} />
      <div className="mt-3">{!homeHidden.has('live-matches') && (fbMatches.length > 0 || crMatches.length > 0) && (
              <div className="mb-3">
                <div className="mb-1.5 flex items-center justify-between gap-2 text-xs font-bold text-white/60">
                  <div className="flex items-center gap-1.5">
                    <button
                      type="button"
                      onClick={() => (setSportTab('football'), setFbLeague(''))}
                      className={`rounded-full px-2.5 py-0.5 text-xs font-bold transition max-md:px-4 max-md:py-3 ${sportTab === 'football' ? 'bg-white text-black' : 'bg-white/10 text-white/75 hover:text-white'}`}
                    >
                      ⚽ {bn ? 'ফুটবল' : 'Football'}
                    </button>
                    <button
                      type="button"
                      onClick={() => (setSportTab('cricket'), setFbLeague(''))}
                      className={`rounded-full px-2.5 py-0.5 text-xs font-bold transition max-md:px-4 max-md:py-3 ${sportTab === 'cricket' ? 'bg-white text-black' : 'bg-white/10 text-white/75 hover:text-white'}`}
                    >
                      🏏 {bn ? 'ক্রিকেট' : 'Cricket'}
                    </button>
                    {matches.some((m) => m.state === 'in') && <span className="ml-1 h-2 w-2 jl-live-dot rounded-full bg-red-500" />}
                  </div>
                  <button
                    type="button"
                    onClick={() => setFbOpen(true)}
                    className="rounded-md px-2 py-0.5 text-[11px] font-bold text-emerald-400 max-md:py-3 max-md:text-xs hover:bg-white/10"
                  >
                    {bn ? 'সব দেখুন →' : 'See all →'}
                  </button>
                </div>
                <Zone className="no-scrollbar flex gap-2.5 overflow-x-auto pb-1">
                  {matches.map((m) => (
                    <F
                      key={m.id}
                      onPress={() => watchMatch(m)}
                      className="w-52 shrink-0 rounded-xl border border-white/10 bg-white/5 p-2.5 text-left transition hover:bg-white/10 [&.is-focused]:border-white [&.is-focused]:bg-white [&.is-focused]:text-black"
                    >
                      <div className="mb-1.5 flex items-center justify-between gap-2 text-[11px]">
                        <span className="truncate font-semibold opacity-70">{m.league}</span>
                        <span className={`shrink-0 rounded px-1.5 py-0.5 font-bold ${m.state === 'in' ? 'bg-red-600 text-white' : 'bg-white/10 opacity-80'}`}>
                          {m.state === 'in' ? liveClockLabel(m.clock) : m.clock}
                        </span>
                      </div>
                      <div className="flex items-center justify-between gap-2 text-xs font-semibold">
                        <span className="flex min-w-0 items-center gap-1.5 truncate">
                          <TeamBadge logo={m.homeLogo} name={m.home} />
                          <span className="truncate">{m.home}</span>
                        </span>
                        <span className="font-black tabular-nums">{m.state === 'pre' ? '-' : m.homeScore}</span>
                      </div>
                      <div className="mt-1 flex items-center justify-between gap-2 text-xs font-semibold">
                        <span className="flex min-w-0 items-center gap-1.5 truncate">
                          <TeamBadge logo={m.awayLogo} name={m.away} />
                          <span className="truncate">{m.away}</span>
                        </span>
                        <span className="font-black tabular-nums">{m.state === 'pre' ? '-' : m.awayScore}</span>
                      </div>
                      {m.state === 'in' && (() => {
                        const probed = Object.prototype.hasOwnProperty.call(activeChans, m.id);
                        const ch = activeChans[m.id];
                        return (
                          <div className={`mt-1.5 truncate text-[10px] font-bold ${ch ? 'text-emerald-400' : 'text-white/45'}`}>
                            {ch
                              ? `▶ ${ch.name}${channelHostLabel(ch.url) ? ` · ${channelHostLabel(ch.url)}` : ''}`
                              : probed
                                ? bn ? 'শুধু স্কোর (ISP-তে চ্যানেল নেই)' : 'Score only (no active ISP channel)'
                                : bn ? 'ISP চ্যানেল যাচাই হচ্ছে…' : 'Checking ISP channel…'}
                          </div>
                        );
                      })()}
                    </F>
                  ))}
                </Zone>
              </div>
            )}
            {searchBar(false)}</div>
      {searching && !list.length && <p className="mt-4 text-sm text-white/60">No channel sounds like “{q}”. Try another spelling or say it again.</p>}
      {!searching && cat === '__fav__' && !list.length && (
        <p className="mt-6 rounded-2xl border border-white/10 bg-white/5 p-6 text-center text-sm text-white/65">
          {bn
            ? 'এখনো কোনো পছন্দের চ্যানেল নেই — যেকোনো চ্যানেলের ♥ আইকনে ট্যাপ করে এখানে যোগ করুন।'
            : 'No favourite channels yet — tap the ♥ icon on any channel to add it here.'}
        </p>
      )}
      <Zone className="mt-5 grid grid-cols-[repeat(auto-fill,minmax(7rem,1fr))] gap-3 md:grid-cols-[repeat(auto-fill,minmax(8.75rem,1fr))]">
        {list.slice(0, shownN).map((c) => {
          const k = keyOf(c);
          return <ChannelTile key={c.serverId + c.id} c={c} fav={favSet.has(k)} on={!!cur && keyOf(cur) === k} sure={!works.size || works.has(k)} bn={bn} onPick={pickTile} onFav={toggleFav} />;
        })}
      </Zone>
      {shownN < list.length && <div key={shownN} ref={more} className="h-px" />}
      {fbOpen && (() => {
        const leagues = [...new Set(matches.map((m) => m.league).filter(Boolean))];
        const filtered = fbLeague ? matches.filter((m) => m.league === fbLeague) : matches;
        const grouped: [string, FootballMatch[]][] = [];
        const map = new Map<string, FootballMatch[]>();
        for (const m of filtered) {
          const k = m.state === 'in' ? (bn ? 'এখন চলছে' : 'Live Now') : fbDateHeader(m.start, bn);
          let arr = map.get(k);
          if (!arr) { arr = []; map.set(k, arr); grouped.push([k, arr]); }
          arr.push(m);
        }
        return (
          <div className="fixed inset-0 z-[95] flex flex-col bg-ink-950">
            <div className="flex items-center justify-between border-b border-white/10 px-4 py-3">
              <div className="flex items-center gap-4">
                <button type="button" onClick={() => setFbOpen(false)} className="grid h-9 w-9 place-items-center rounded-full hover:bg-white/10">
                  <ArrowLeft className="h-5 w-5" />
                </button>
                {(['football', 'cricket'] as const).map((sp) => (
                  <button key={sp} type="button" onClick={() => (setSportTab(sp), setFbLeague(''))} className="text-left">
                    <div className={`text-base font-black transition ${sportTab === sp ? 'text-white' : 'text-white/50 hover:text-white/80'}`}>
                      {sp === 'football' ? (bn ? 'ফুটবল' : 'Football') : (bn ? 'ক্রিকেট' : 'Cricket')}
                    </div>
                    <div className={`mt-0.5 h-0.5 rounded transition-all ${sportTab === sp ? 'w-8 bg-white' : 'w-0 bg-transparent'}`} />
                  </button>
                ))}
              </div>
              <button type="button" onClick={() => void refreshFootball()} className="grid h-9 w-9 place-items-center rounded-full bg-white/10 text-emerald-400 hover:bg-white/20">
                <RefreshCw className={`h-4 w-4 ${fbRefreshing ? 'animate-spin' : ''}`} />
              </button>
            </div>
            <div className="no-scrollbar flex gap-2 overflow-x-auto px-4 py-3">
              {['', ...leagues].map((lg) => (
                <button
                  key={lg || 'all'}
                  type="button"
                  onClick={() => setFbLeague(lg)}
                  className={`shrink-0 rounded-full px-4 py-1.5 text-xs font-bold transition max-md:py-3 ${fbLeague === lg ? 'bg-white text-black' : 'bg-white/10 text-white hover:bg-white/20'}`}
                >
                  {lg || (bn ? 'সব' : 'All')}
                </button>
              ))}
            </div>
            <div className="flex-1 overflow-y-auto px-4 pb-10">
              {grouped.map(([hdr, list]) => (
                <div key={hdr} className="mb-4">
                  <div className="mb-2 text-xs font-bold text-white/60">{hdr}</div>
                  <div className="space-y-2.5">
                    {list.map((m) => {
                      const p = bdParts(m.start);
                      const isLive = m.state === 'in';
                      const isPre = m.state === 'pre';
                      const saved = fbNotify.includes(m.id);
                      const ch = activeChans[m.id];
                      const probed = Object.prototype.hasOwnProperty.call(activeChans, m.id);
                      const host = ch ? channelHostLabel(ch.url) : '';
                      return (
                        <div
                          key={m.id}
                          onClick={() => watchMatch(m)}
                          className="flex cursor-pointer items-center gap-3 rounded-2xl border border-white/10 bg-white/5 px-3.5 py-3 transition hover:bg-white/10"
                        >
                          <div className="w-12 shrink-0 text-center">
                            {isLive ? (
                              <div className="flex flex-col items-center gap-0.5">
                                <span className="rounded bg-red-600 px-1.5 py-0.5 text-[10px] font-black">LIVE</span>
                                <span className="text-[11px] font-bold text-red-400">{m.clock.toLowerCase() === "live" ? "NOW" : m.clock}</span>
                              </div>
                            ) : (
                              <span className="text-sm font-bold text-white/75">{isPre && p ? `${p.hh}:${p.mm}` : 'FT'}</span>
                            )}
                          </div>
                          <div className="min-w-0 flex-1 space-y-1.5">
                            <div className="flex items-center justify-between gap-2 text-sm font-semibold">
                              <span className="flex min-w-0 items-center gap-2 truncate">
                                <TeamBadge logo={m.homeLogo} name={m.home} />
                                <span className="truncate">{m.home}</span>
                              </span>
                              {!isPre && <span className="font-black tabular-nums">{m.homeScore}</span>}
                            </div>
                            <div className="flex items-center justify-between gap-2 text-sm font-semibold">
                              <span className="flex min-w-0 items-center gap-2 truncate">
                                <TeamBadge logo={m.awayLogo} name={m.away} />
                                <span className="truncate">{m.away}</span>
                              </span>
                              {!isPre && <span className="font-black tabular-nums">{m.awayScore}</span>}
                            </div>
                            {isLive && (
                              <div className={`truncate text-[11px] font-bold ${ch ? 'text-emerald-400' : 'text-white/45'}`}>
                                {ch
                                  ? `▶ ${ch.name}${host ? ` · ${host}` : ''}`
                                  : probed
                                    ? bn ? 'শুধু স্কোর (ISP-তে চালু চ্যানেল নেই)' : 'Score only (no active ISP channel)'
                                    : bn ? 'ISP চ্যানেল যাচাই হচ্ছে…' : 'Checking ISP channels…'}
                              </div>
                            )}
                          </div>
                          <div className="h-8 w-px shrink-0 bg-white/10" />
                          {isLive ? (
                            <button
                              type="button"
                              onClick={(e) => { e.stopPropagation(); watchMatch(m); }}
                              className={`shrink-0 rounded-lg px-3 py-1.5 text-xs font-extrabold ${
                                ch
                                  ? 'bg-emerald-600 text-white'
                                  : probed
                                    ? 'bg-white/10 text-white/55'
                                    : 'bg-brand text-white'
                              }`}
                            >
                              {ch ? (bn ? 'দেখুন' : 'Watch') : probed ? (bn ? 'স্কোর' : 'Score') : (bn ? 'দেখুন' : 'Watch')}
                            </button>
                          ) : isPre ? (
                            <button
                              type="button"
                              onClick={(e) => { e.stopPropagation(); toggleNotify(m); }}
                              className={`flex shrink-0 items-center gap-1 rounded-lg px-2.5 py-1.5 text-xs font-bold text-emerald-300 ${saved ? 'bg-emerald-800/80' : 'bg-teal-900/70'}`}
                            >
                              {saved ? <BellRing className="h-3.5 w-3.5" /> : <Bell className="h-3.5 w-3.5" />}
                              <span>{saved ? (bn ? 'সেভ' : 'Saved') : (bn ? 'জানাও' : 'Notify')}</span>
                            </button>
                          ) : (
                            <span className="shrink-0 text-[11px] text-white/40">{m.league}</span>
                          )}
                        </div>
                      );
                    })}
                  </div>
                </div>
              ))}
            </div>
          </div>
        );
      })()}

      {scoreOnlyMatch && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm"
          onClick={() => setScoreOnlyMatch(null)}
        >
          <div
            className="w-full max-w-md rounded-2xl border border-white/15 bg-ink-900 p-5 shadow-2xl"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="mb-3 flex items-center justify-between gap-2">
              <div className="flex min-w-0 items-center gap-2">
                <span className="inline-flex items-center gap-1.5 rounded-full border border-red-500/40 bg-red-600/20 px-2.5 py-0.5 text-[10px] font-extrabold text-red-300">
                  <span className="h-1.5 w-1.5 rounded-full bg-red-500" />
                  {scoreOnlyMatch.state === 'in'
                    ? (scoreOnlyMatch.clock && scoreOnlyMatch.clock.toLowerCase() !== 'live' ? `LIVE ${scoreOnlyMatch.clock}` : 'LIVE NOW')
                    : (bn ? 'লাইভ স্কোর' : 'LIVE SCORE')}
                </span>
                <span className="truncate text-xs font-semibold text-white/60">
                  {scoreOnlyMatch.code === 'cricket' ? '🏏 ' : '⚽ '}
                  {scoreOnlyMatch.league}
                </span>
              </div>
              <div className="flex shrink-0 items-center gap-1.5">
                <PopupLangToggle />
                <button
                  type="button"
                  onClick={() => setScoreOnlyMatch(null)}
                  className="rounded-lg p-1 text-white/50 hover:bg-white/10 hover:text-white"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>
            </div>

            <div className="mb-3.5 space-y-2 rounded-xl border border-white/10 bg-ink-800/80 px-3.5 py-3">
              <div className="flex items-center justify-between gap-2 text-sm font-bold">
                <span className="flex min-w-0 items-center gap-2 truncate">
                  <TeamBadge logo={scoreOnlyMatch.homeLogo} name={scoreOnlyMatch.home} />
                  <span className="truncate">{scoreOnlyMatch.home}</span>
                </span>
                <span className="font-black tabular-nums">{scoreOnlyMatch.homeScore || '—'}</span>
              </div>
              <div className="flex items-center justify-between gap-2 text-sm font-bold">
                <span className="flex min-w-0 items-center gap-2 truncate">
                  <TeamBadge logo={scoreOnlyMatch.awayLogo} name={scoreOnlyMatch.away} />
                  <span className="truncate">{scoreOnlyMatch.away}</span>
                </span>
                <span className="font-black tabular-nums">{scoreOnlyMatch.awayScore || '—'}</span>
              </div>
            </div>

            <div className="mb-4 flex items-start gap-2.5 rounded-xl border border-amber-500/30 bg-amber-500/10 p-3">
              <Tv className="mt-0.5 h-5 w-5 shrink-0 text-amber-400" />
              <div>
                <div className="text-xs font-extrabold text-amber-200">
                  {bn ? 'শুধুমাত্র লাইভ স্কোর' : 'Live Score Only'}
                </div>
                <p className="mt-1 text-xs leading-relaxed text-white/75">
                  {bn
                    ? 'আপনি এখানে এই ম্যাচের লাইভ স্কোর দেখতে পারবেন, তবে ম্যাচটি যে টিভি চ্যানেলে দেখানো হচ্ছে সেটি আপনার বর্তমান চালু থাকা ISP Live TV IP-তে নেই।'
                    : 'You can follow the live score here, but the TV channel broadcasting this match is not available on your active ISP Live TV IP.'}
                </p>
              </div>
            </div>

            <button
              type="button"
              onClick={() => setScoreOnlyMatch(null)}
              className="w-full rounded-xl bg-brand py-2.5 text-xs font-extrabold text-white shadow hover:opacity-95"
            >
              {bn ? 'বুঝেছি' : 'Got it'}
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
