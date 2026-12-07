import { lazy, Suspense, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { HashRouter, Route, Routes, useLocation, useNavigate } from 'react-router-dom';
import { Splash } from './components/AnimatedLogo';
import { BottomNav, SideNav } from './components/Nav';
import { ScanDone } from './components/ScanDone';
import { WhatsNew } from './components/WhatsNew';
import { PostPopup } from './components/PostPopup';
import { Button, PageLoader, Zone } from './components/ui';
import { init } from './lib/engine';
import { applyUpdateNow, initUpdater } from './lib/updater';
import { t, useLang } from './lib/i18n';
import { openUrl } from './lib/native';
import { setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { backGuard, exitApp, onBack } from './lib/native';
import { isAndroid, isTV } from './lib/platform';
import { settings } from './lib/settings';
import { useStore } from './lib/store';
import { Home } from './pages/Home';
import { Onboarding } from './pages/Onboarding';
const Browse = lazy(() => import('./pages/Browse').then((m) => ({ default: m.Browse })));
const TitlePage = lazy(() => import('./pages/Title').then((m) => ({ default: m.TitlePage })));
const Search = lazy(() => import('./pages/Search').then((m) => ({ default: m.Search })));
const SettingsPage = lazy(() => import('./pages/Settings').then((m) => ({ default: m.SettingsPage })));
const Servers = lazy(() => import('./pages/Servers').then((m) => ({ default: m.Servers })));
const MyList = lazy(() => import('./pages/MyList').then((m) => ({ default: m.MyList })));
const Files = lazy(() => import('./pages/Files').then((m) => ({ default: m.Files })));
const Live = lazy(() => import('./pages/Live').then((m) => ({ default: m.Live })));
const Player = lazy(() => import('./pages/Player').then((m) => ({ default: m.Player })));

function Shell() {
  const nav = useNavigate();
  const loc = useLocation();
  const toast = useStore((s) => s.toast);
  const ready = useStore((s) => s.ready);
  // splash: shutters open while the library loads (at least ~1.4 s so the animation finishes)
  const [splash, setSplash] = useState<'on' | 'leaving' | 'off'>('on');
  const [minTime, setMinTime] = useState(false);
  useEffect(() => {
    const t = setTimeout(() => setMinTime(true), 1400);
    return () => clearTimeout(t);
  }, []);
  useEffect(() => {
    if (ready && minTime && splash === 'on') {
      setSplash('leaving');
      setTimeout(() => setSplash('off'), 500);
    }
  }, [ready, minTime, splash]);
  const onboarded = useSyncExternalStore(settings.subscribe, () => settings.get().onboarded);
  const fullscreen = loc.pathname.startsWith('/play');

  const navRef = useRef(nav);
  navRef.current = nav;
  useEffect(() => {
    init();
    initUpdater();
    // safety net: if the remote's cursor is ever lost (its button vanished with a page), the next
    // arrow key brings it back to the side menu instead of doing nothing
    const lost = (e: KeyboardEvent) => {
      if (!isTV() || !/^Arrow/.test(e.key) || document.querySelector('.is-focused')) return;
      if (!(document.activeElement as HTMLElement | null)?.closest?.('nav')) return; // first press on a page wakes the cursor as usual
      e.preventDefault();
      e.stopPropagation();
      try {
        setFocus('NAV');
      } catch {
        /* no menu on this screen */
      }
    };
    document.addEventListener('keydown', lost, true);
    // registered once for the app's lifetime (re-registering on every page made Back jump several pages)
    return onBack(() => {
      if (backGuard.fn?.()) return; // e.g. live TV in full screen: Back only leaves full screen
      // TV: RETURN first brings the remote to the side menu (on any normal page); from the menu it goes back.
      // Full-screen screens (player, live TV) still just go back.
      const inMenu = !!(document.activeElement as HTMLElement | null)?.closest?.('nav');
      // player, live TV and a movie's page: RETURN goes straight back (to the list / category you came from)
      const fullScreen = /^#\/(play|live|title)/.test(location.hash);
      const home = location.hash === '#/' || location.hash === '';
      const goBack = () => {
        if (home) return exitApp();
        // nothing to go back to (app opened straight on this page) → Home instead of doing nothing
        const idx = (window.history.state as { idx?: number } | null)?.idx ?? 0;
        if (idx > 0) navRef.current(-1);
        else navRef.current('/', { replace: true });
      };
      if (isTV() && !inMenu && !fullScreen) {
        try {
          setFocus('NAV');
        } catch {
          /* no side menu on this screen */
        }
        // the menu couldn't take focus (hidden / not on this page) → don't swallow the press, go back
        if (!(document.activeElement as HTMLElement | null)?.closest?.('nav')) goBack();
        return;
      }
      goBack();
    });
  }, []);

  useEffect(() => {
    document.documentElement.lang = settings.get().lang;
  });

  const splashEl = splash !== 'off' ? <Splash leaving={splash === 'leaving'} /> : null;
  if (!onboarded)
    return (
      <>
        <Onboarding />
        {splashEl}
      </>
    );

  return (
    <div className="min-h-screen">
      {splashEl}
      {!fullscreen && <SideNav />}
      {!fullscreen && <ScanDone />}
      <WhatsNew hidden={fullscreen} />
      <PostPopup hidden={fullscreen} />
      <main className={fullscreen ? '' : 'pb-20 md:pb-0 md:pl-[4.75rem]'}>
        <Suspense
          fallback={<PageLoader />}
        >
        <div key={loc.pathname} className="animate-pageIn">
        <Routes location={loc}>
          <Route path="/" element={<Home />} />
          <Route path="/browse/:id" element={<Browse />} />
          <Route path="/title/:key" element={<TitlePage />} />
          <Route path="/play" element={<Player />} />
          <Route path="/live" element={<Live />} />
          <Route path="/search" element={<Search />} />
          <Route path="/mylist" element={<MyList />} />
          <Route path="/servers" element={<Servers />} />
          <Route path="/files/:id" element={<Files />} />
          <Route path="/settings" element={<SettingsPage />} />
        </Routes>
        </div>
        </Suspense>
      </main>
      {!fullscreen && <BottomNav />}
      {!fullscreen && <UpdateBar />}
      {toast && (
        <div
          key={toast.id}
          className={`fixed left-1/2 top-5 z-50 max-w-[90vw] animate-toastIn rounded-2xl px-5 py-3 text-sm font-semibold shadow-2xl backdrop-blur-xl ${
            toast.kind === 'err' ? 'bg-red-600/90' : 'bg-white/95 text-black'
          }`}
        >
          {toast.text}
        </div>
      )}
    </div>
  );
}

/** "A new Janala is ready": reload (PC); on Android the new APK downloads inside the app with a
 *  progress bar, then Android's own install screen opens (no browser, no download page). */
type ApkUpdate = {
  download(o: { url: string }): Promise<{ path: string }>;
  install(): Promise<{ needsPermission: boolean }>;
  addListener(e: 'progress', f: (p: { percent: number }) => void): Promise<{ remove(): void }>;
};
function UpdateBar() {
  const bn = useLang() === 'bn';
  const ui = useStore((s) => s.uiUpdateReady);
  const nat = useStore((s) => s.nativeUpdate);
  const [hidden, setHidden] = useState(false);
  const [pct, setPct] = useState<number | null>(null);
  const [ready, setReady] = useState(false);
  const [perm, setPerm] = useState(false);
  if (hidden || (!ui && !nat)) return null;

  async function apk(): Promise<ApkUpdate | null> {
    if (!isAndroid()) return null;
    const { registerPlugin } = await import('@capacitor/core');
    return registerPlugin<ApkUpdate>('ApkUpdate');
  }
  async function install() {
    const p = await apk();
    const r = await p!.install();
    setPerm(r.needsPermission); // first time: Android asks to allow installs from Janala, then tap again
  }
  async function update() {
    if (!nat) return applyUpdateNow();
    try {
      const p = await apk();
      if (!p || nat.kind !== 'android') throw new Error('no in-app update');
      const h = await p.addListener('progress', (e) => setPct(e.percent));
      setPct(0);
      await p.download({ url: nat.url });
      h.remove();
      setPct(100);
      setReady(true);
      await install();
    } catch {
      // an older app without in-app update (or no internet): the old way, through the browser
      setPct(null);
      openUrl(nat.url);
    }
  }
  const label = !nat
    ? t('reloadNow')
    : ready
      ? bn ? 'ইনস্টল করুন' : 'Install'
      : pct !== null
        ? `${bn ? 'নামানো হচ্ছে' : 'Downloading'} ${pct >= 0 ? pct + '%' : '…'}`
        : bn ? 'আপডেট করুন' : 'Update';
  return (
    <Zone className="fixed bottom-24 left-1/2 z-40 w-[min(36rem,92vw)] -translate-x-1/2 animate-toastIn overflow-hidden rounded-2xl bg-ink-900 text-sm shadow-2xl ring-1 ring-white/15 md:bottom-6">
      <div className="flex items-center px-4 py-3">
        <span className="mr-3 flex-1 font-semibold text-white">
          {nat ? (perm ? (bn ? 'Janala-কে ইনস্টলের অনুমতি দিন, তারপর আবার "ইনস্টল করুন" চাপুন' : 'Allow installs from Janala, then tap Install again') : t('newAppVersion')) : t('updateReady')}
        </span>
        <Button autoFocus variant="danger" disabled={pct !== null && !ready} onPress={() => (ready ? install() : update())} className="mr-2 whitespace-nowrap px-4 py-2">
          {label}
        </Button>
        <Button variant="ghost" onPress={() => setHidden(true)} className="px-2 py-2 text-white/60">
          ✕
        </Button>
      </div>
      {pct !== null && !ready && (
        <div className="h-1.5 w-full bg-white/10">
          <div className="h-full bg-brand transition-[width] duration-300" style={{ width: `${Math.max(3, pct)}%` }} />
        </div>
      )}
    </Zone>
  );
}

export function App() {
  return (
    <HashRouter>
      <Shell />
    </HashRouter>
  );
}
