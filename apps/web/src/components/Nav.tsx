import { Clapperboard, Home, Radio, Search, Server, Settings, Tv } from 'lucide-react';
import { useLocation, useNavigate } from 'react-router-dom';
import { t, useLang, type TKey } from '../lib/i18n';
import { useStore } from '../lib/store';
import { F, Zone } from './ui';

const ITEMS: { to: string; icon: typeof Home; label: TKey }[] = [
  { to: '/search', icon: Search, label: 'search' },
  { to: '/', icon: Home, label: 'home' },
  { to: '/browse/movies', icon: Clapperboard, label: 'movies' },
  { to: '/browse/series', icon: Tv, label: 'series' },
  { to: '/live', icon: Radio, label: 'live' },
  { to: '/servers', icon: Server, label: 'servers' },
  { to: '/settings', icon: Settings, label: 'settings' },
];

export function Logo({ small }: { small?: boolean }) {
  return (
    <div className="flex items-center gap-2 select-none">
      <img src="./icon.svg" alt="জানালা" className={small ? 'h-9 w-9' : 'h-11 w-11'} />
      {!small && (
        <span className="flex flex-col leading-none">
          <span className="font-bn text-[1.65rem] font-semibold">জানালা</span>
          <span className="mt-1 text-[0.6rem] font-semibold tracking-[.45em] text-amber-400">JANALA</span>
        </span>
      )}
    </div>
  );
}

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
  if (scan.active) {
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
  useLang();
  const nav = useNavigate();
  const { pathname } = useLocation();
  const sig = useIpSignal();
  return (
    <Zone as="nav" focusKey="NAV" trapVertical className="group/nav fixed inset-y-0 left-0 z-40 hidden w-[4.75rem] flex-col items-center gap-1 bg-gradient-to-r from-black via-black/80 to-transparent py-6 md:flex">
      <div className="mb-6">
        <Logo small />
      </div>
      {ITEMS.map(({ to, icon: Icon, label }) => {
        const active = to === '/' ? pathname === '/' : pathname.startsWith(to);
        return (
          <F
            key={to}
            onPress={() => nav(to)}
            title={t(label)}
            className={`relative grid h-12 w-12 place-items-center rounded-2xl ${active ? 'text-white' : 'text-white/50'} hover:bg-white/10 hover:text-white [&.is-focused]:bg-white [&.is-focused]:text-black`}
          >
            <Icon className="h-6 w-6" strokeWidth={active ? 2.4 : 1.8} />
            {active && <span className="absolute -left-3 top-1/2 h-6 w-1 -translate-y-1/2 rounded-full bg-brand" />}
            <span className="pointer-events-none absolute left-14 whitespace-nowrap rounded-lg bg-white px-2.5 py-1 text-sm font-semibold text-black opacity-0 shadow-lg transition group-[.is-focused]:opacity-100 [.is-focused>&]:opacity-100">
              {t(label)}
            </span>
          </F>
        );
      })}
      {(sig.busy || sig.onlineCount > 0) && (
        <F
          onPress={() => nav('/servers')}
          title={sig.tooltip}
          className={`relative mt-2.5 flex w-12 flex-col items-center justify-center gap-1 rounded-2xl border py-2 ${
            sig.busy ? 'border-emerald-400/35 bg-emerald-500/10 text-emerald-300' : 'border-white/10 bg-white/5 text-white/60'
          } hover:bg-emerald-500/20 [&.is-focused]:bg-white [&.is-focused]:text-black`}
        >
          <span className="relative flex h-2.5 w-2.5 items-center justify-center">
            {sig.busy && <span className="ip-signal-ring absolute inset-0 rounded-full bg-emerald-400" />}
            <span className={`relative h-2.5 w-2.5 rounded-full ${sig.busy ? 'ip-signal-dot bg-emerald-400' : 'bg-emerald-500/80'}`} />
          </span>
          <span className="text-[0.5625rem] font-bold leading-none tracking-wider uppercase">{sig.busy ? sig.tag : 'IP'}</span>
          {sig.counter && <span className="max-w-full truncate px-0.5 text-[0.5625rem] font-semibold leading-none opacity-85">{sig.counter}</span>}
          <span className="pointer-events-none absolute left-14 whitespace-nowrap rounded-lg bg-white px-2.5 py-1 text-sm font-semibold text-black opacity-0 shadow-lg transition group-[.is-focused]:opacity-100 [.is-focused>&]:opacity-100">
            {sig.tooltip}
          </span>
        </F>
      )}
    </Zone>
  );
}

export function BottomNav() {
  useLang();
  const nav = useNavigate();
  const { pathname } = useLocation();
  const sig = useIpSignal();
  const items = ITEMS; // all 7, Settings included, so it's one tap away on phones
  return (
    <>
      {sig.busy && (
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
      <nav className="fixed inset-x-0 bottom-0 z-40 flex justify-around border-t border-white/5 bg-ink-950/90 pb-[env(safe-area-inset-bottom)] backdrop-blur-xl md:hidden">
        {items.map(({ to, icon: Icon, label }) => {
          const active = to === '/' ? pathname === '/' : pathname.startsWith(to);
          const showDot = to === '/settings' && (sig.busy || sig.onlineCount > 0);
          return (
            <button key={to} onClick={() => nav(to)} className={`relative flex min-w-0 flex-1 flex-col items-center gap-0.5 py-2 text-[0.625rem] ${active ? 'text-white' : 'text-white/45'}`}>
              <Icon className="h-5 w-5" strokeWidth={active ? 2.4 : 1.8} />
              <span className="flex items-center justify-center gap-1 truncate text-center">
                {showDot && <span className={`h-1.5 w-1.5 shrink-0 rounded-full ${sig.busy ? 'ip-signal-dot bg-emerald-400' : 'bg-emerald-500/80'}`} />}
                <span className="truncate">{t(label)}</span>
              </span>
            </button>
          );
        })}
      </nav>
    </>
  );
}
