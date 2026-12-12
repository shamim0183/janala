import { Bookmark, Clapperboard, Heart, Home, Radio, Search, Server, Settings, Tv, Volume2, VolumeX } from 'lucide-react';
import { useEffect, useState, useSyncExternalStore } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { t, useLang, type TKey } from '../lib/i18n';
import { useStore } from '../lib/store';
import { triggerSupportPopupPreview } from '../features/sync/presentation/SyncPanels';
import { settings } from '../lib/settings';
import { toggleBgMusic } from '../lib/bgMusic';
import { F, Zone } from './ui';

const ITEMS: { to: string; icon: typeof Home; label: TKey }[] = [
  { to: '/search', icon: Search, label: 'search' },
  { to: '/', icon: Home, label: 'home' },
  { to: '/browse/movies', icon: Clapperboard, label: 'movies' },
  { to: '/browse/series', icon: Tv, label: 'series' },
  { to: '/live', icon: Radio, label: 'live' },
  { to: '/mylist', icon: Bookmark, label: 'myList' },
  { to: '/servers', icon: Server, label: 'servers' },
  { to: '/settings', icon: Settings, label: 'settings' },
];

export function Logo({ small }: { small?: boolean }) {
  // English is the default everywhere: the name is "Janala"; বাংলা shows জানালা with JANALA under it
  const bn = useLang() === 'bn';
  return (
    <div className="flex items-center gap-2 select-none">
      <img src="./icon.svg" alt="Janala" className={small ? 'h-9 w-9' : 'h-11 w-11'} />
      {!small &&
        (bn ? (
          <span className="flex flex-col leading-none">
            <span className="font-bn text-[1.65rem] font-semibold">জানালা</span>
            <span className="mt-1 text-[0.6rem] font-semibold tracking-[.45em] text-amber-400">JANALA</span>
          </span>
        ) : (
          <span className="text-[1.6rem] font-black leading-none tracking-tight">Janala</span>
        ))}
    </div>
  );
}

// the remote moving down the menu opens each page beside it (no OK needed); live TV takes the
// whole screen, so that one still waits for OK
let peek: ReturnType<typeof setTimeout> | undefined;
const OPEN_ON_FOCUS = (to: string) => to !== '/live';

function useIpSignal() {
  const scan = useStore((s) => s.scan);
  const probing = useStore((s) => s.probing);
  const discovery = useStore((s) => s.discovery);
  const onlineCount = useStore((s) => s.servers.filter((x) => x.enabled !== false && x.reachable).length);

  if (discovery?.active) {
    const pct = discovery.total ? `${discovery.done}/${discovery.total}` : '';
    return {
      busy: true,
      tag: 'IP',
      counter: pct,
      tooltip: `${t('discovering')}${pct ? ` (${pct})` : ''}`,
      onlineCount,
    };
  }
  if (probing?.active) {
    const pct = probing.total ? `${probing.done}/${probing.total}` : '';
    return {
      busy: true,
      tag: 'IP',
      counter: pct,
      tooltip: `${t('checkingIps')}${pct ? ` (${pct})` : ''}`,
      onlineCount,
    };
  }
  if (scan.active && !scan.quiet) {
    return {
      busy: true,
      tag: 'SCAN',
      counter: scan.items ? String(scan.items) : '…',
      tooltip: `${t('scanning')}${scan.server ? `: ${scan.server}` : ''}${scan.items ? ` (${scan.items})` : ''}`,
      onlineCount,
    };
  }
  return {
    busy: false,
    tag: 'OK',
    counter: onlineCount ? String(onlineCount) : '',
    tooltip: onlineCount ? `${onlineCount} ${t('serversOnline')}` : '',
    onlineCount,
  };
}

export function SideNav() {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const { pathname } = useLocation();
  const sig = useIpSignal();
  const musicOn = useSyncExternalStore(settings.subscribe, () => settings.get().bgMusic);
  const [hideScan, setHideScan] = useState(false);

  useEffect(() => {
    if (!sig.busy) {
      setHideScan(false);
      return;
    }
    const id = window.setTimeout(() => setHideScan(true), 60_000);
    return () => clearTimeout(id);
  }, [sig.busy]);

  // coming into the menu, the remote lands on the page you are on (not whichever icon is nearest)
  const here = ITEMS.find(({ to }) => (to === '/' ? pathname === '/' : pathname.startsWith(to)))?.to ?? '/';
  return (
    <Zone as="nav" focusKey="NAV" menu preferred={'NAV:' + here} className="group/nav fixed inset-y-0 left-0 z-40 hidden w-[4.75rem] flex-col items-center gap-1 bg-gradient-to-r from-black via-black/80 to-transparent py-6 md:flex">
      <div className="mb-6">
        <Logo small />
      </div>
      {ITEMS.map(({ to, icon: Icon, label }) => {
        const active = to === '/' ? pathname === '/' : pathname.startsWith(to);
        return (
          <F
            key={to}
            focusKey={'NAV:' + to}
            onPress={() => (clearTimeout(peek), nav(to))}
            onFocused={() => {
              clearTimeout(peek);
              if (!active && OPEN_ON_FOCUS(to)) peek = setTimeout(() => nav(to), 300);
            }}
            title={t(label)}
            className={`relative grid h-12 w-12 place-items-center rounded-2xl ${active ? 'text-white' : 'text-white/50'} hover:bg-white/10 hover:text-white [&.is-focused]:bg-white [&.is-focused]:text-black`}
          >
            <Icon className="h-6 w-6" strokeWidth={active ? 2.4 : 1.8} />
            {active && <span className="absolute -left-3 top-1/2 h-6 w-1 -translate-y-1/2 rounded-full bg-brand" />}
            <span className="pointer-events-none absolute left-14 whitespace-nowrap rounded-lg bg-white px-2.5 py-1 text-sm font-semibold text-black opacity-0 shadow-lg [.is-focused>&]:opacity-100">
              {t(label)}
            </span>
          </F>
        );
      })}
      {/* Remote-focusable ❤️ Support rail item (always available on TV & desktop) */}
      <F
        focusKey="NAV:/support"
        onPress={() => {
          clearTimeout(peek);
          triggerSupportPopupPreview();
        }}
        title={bn ? 'সাপোর্ট' : 'Support'}
        className="relative mt-2 grid h-12 w-12 place-items-center rounded-2xl text-pink-400 hover:bg-pink-500/20 hover:text-pink-300 [&.is-focused]:bg-[#E2136E] [&.is-focused]:text-white"
      >
        <Heart className="h-6 w-6 fill-current" strokeWidth={2} />
        <span className="pointer-events-none absolute left-14 whitespace-nowrap rounded-lg bg-[#E2136E] px-2.5 py-1 text-sm font-bold text-white opacity-0 shadow-lg [.is-focused>&]:opacity-100">
          ❤️ {bn ? 'সাপোর্ট' : 'Support'}
        </span>
      </F>
      {/* 1-tap Background Theme Music mute / unmute (TV remote & desktop) */}
      <F
        focusKey="NAV:/music"
        onPress={() => {
          clearTimeout(peek);
          toggleBgMusic();
        }}
        title={musicOn ? (bn ? 'থিম মিউজিক মিউট করুন' : 'Mute Theme Music') : (bn ? 'থিম মিউজিক চালু করুন' : 'Play Theme Music')}
        className={`relative mt-1 grid h-11 w-11 place-items-center rounded-2xl transition ${musicOn ? 'text-amber-300 hover:bg-amber-400/15' : 'text-white/35 hover:bg-white/10 hover:text-white/70'} [&.is-focused]:bg-white [&.is-focused]:text-black`}
      >
        {musicOn ? <Volume2 className="h-5 w-5" strokeWidth={2.2} /> : <VolumeX className="h-5 w-5" strokeWidth={2} />}
        <span className="pointer-events-none absolute left-14 whitespace-nowrap rounded-lg bg-white px-2.5 py-1 text-sm font-semibold text-black opacity-0 shadow-lg [.is-focused>&]:opacity-100">
          {musicOn ? (bn ? 'মিউজিক চালু (মিউট করুন)' : 'Music On (Mute)') : (bn ? 'মিউজিক মিউট (চালু করুন)' : 'Music Muted (Unmute)')}
        </span>
      </F>
      {/* busy signal: one small turning green ring at the bottom of the menu; auto-hides after 1 min
          so long background scans stay quiet and never irritate the user */}
      {sig.busy && !hideScan && (
        <div className="relative mt-auto flex flex-col items-center gap-1" title={sig.tooltip}>
          <div className="relative grid h-10 w-10 place-items-center">
            <span className="absolute h-10 w-10 animate-spin rounded-full border-[3px] border-bd-green/20 border-t-bd-green" style={{ animationDuration: '1.1s' }} />
            <span className="text-[0.5625rem] font-bold text-bd-green">{sig.tag}</span>
          </div>
          {sig.counter && <span className="max-w-[4.5rem] truncate text-[0.5625rem] font-semibold leading-none text-bd-green/90">{sig.counter}</span>}
        </div>
      )}
    </Zone>
  );
}

export function BottomNav() {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const { pathname } = useLocation();
  const sig = useIpSignal();
  const musicOn = useSyncExternalStore(settings.subscribe, () => settings.get().bgMusic);
  const hideMusicBtn = pathname.startsWith('/live');
  // phones: My List lives on Home as rows (8 icons would be too tight); Settings one tap away
  const items = ITEMS.filter((i) => i.to !== '/mylist');
  return (
    <>
      {/* background work (server search, reading titles) runs quietly: the floating bubble on every
          screen annoyed people. The Servers page shows the progress, the Settings dot pulses. */}
      {false && sig.busy && (
        <button
          type="button"
          onClick={() => nav('/servers')}
          className="fixed bottom-[4.1rem] right-3 z-40 flex items-center gap-2 rounded-full border border-emerald-400/35 bg-ink-950/95 px-3 py-1.5 text-[0.6875rem] font-semibold text-emerald-300 shadow-lg md:hidden"
        >
          <span className="relative flex h-2 w-2 items-center justify-center">
            <span className="ip-signal-ring absolute inset-0 rounded-full bg-emerald-400" />
            <span className="ip-signal-dot relative h-2 w-2 rounded-full bg-emerald-400" />
          </span>
          <span>{sig.tooltip}</span>
        </button>
      )}
      {!hideMusicBtn && (
        <button
          type="button"
          onClick={toggleBgMusic}
          aria-label={musicOn ? (bn ? 'থিম মিউজিক মিউট করুন' : 'Mute Theme Music') : (bn ? 'থিম মিউজিক চালু করুন' : 'Play Theme Music')}
          title={musicOn ? (bn ? 'থিম মিউজিক মিউট করুন' : 'Mute Theme Music') : (bn ? 'থিম মিউজিক চালু করুন' : 'Play Theme Music')}
          className={`fixed bottom-[4.6rem] right-3 z-40 grid h-10 w-10 place-items-center rounded-full border shadow-xl backdrop-blur-xl transition active:scale-95 md:hidden ${
            musicOn
              ? 'border-amber-400/40 bg-ink-950/90 text-amber-300'
              : 'border-white/15 bg-ink-950/80 text-white/45'
          }`}
        >
          {musicOn ? <Volume2 className="h-4 w-4" strokeWidth={2.2} /> : <VolumeX className="h-4 w-4" strokeWidth={2} />}
        </button>
      )}
      <nav className="fixed inset-x-0 bottom-0 z-40 flex justify-around border-t border-white/5 bg-ink-950/95 px-1 pb-[env(safe-area-inset-bottom)] backdrop-blur-xl md:hidden">
        {items.map(({ to, icon: Icon, label }) => {
          const active = to === '/' ? pathname === '/' : pathname.startsWith(to);
          const showDot = to === '/settings' && (sig.busy || sig.onlineCount > 0);
          return (
            <button
              key={to}
              type="button"
              onClick={() => nav(to)}
              className={`relative flex min-w-0 flex-1 flex-col items-center gap-0.5 py-1.5 text-[0.625rem] font-semibold transition ${active ? 'text-white' : 'text-white/50'}`}
            >
              <span className={`relative grid h-7 w-11 place-items-center rounded-full transition ${active ? 'bg-brand text-white shadow-sm' : ''}`}>
                <Icon className="h-4 w-4" strokeWidth={active ? 2.4 : 1.9} />
                {showDot && (
                  <span className={`absolute right-1.5 top-1 h-1.5 w-1.5 rounded-full ${sig.busy ? 'ip-signal-dot bg-emerald-400' : 'bg-emerald-500'}`} />
                )}
              </span>
              <span className="truncate">{t(label)}</span>
            </button>
          );
        })}
      </nav>
    </>
  );
}
