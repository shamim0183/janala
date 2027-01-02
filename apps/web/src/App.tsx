/**
 * The app's frame: which address opens which page, the Back button, and the cards that can show on any page
 * (update card, new internet, restricted device).
 * নতুন পেজ যোগ: নিচের `lazy(...)` তালিকা আর `<Route>` তালিকা, দুই জায়গায়। পেজের ভেতরের জিনিস features/ ফোল্ডারে।
 */
import { Capacitor, registerPlugin } from '@capacitor/core';
import { refreshSiteLink, siteHost } from './lib/siteLink';
import { canPickFiles, mediaFileOf, niceName, progressKeyOf, takeIncomingVideo } from './lib/localVideos';
import { lazy, Suspense, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { HashRouter, Route, Routes, useLocation, useNavigate } from 'react-router-dom';
import { Splash } from './components/AnimatedLogo';
import { ErrorBoundary } from './components/ErrorBoundary';
import { pageFile } from './lib/pageFile';
import { BottomNav, SideNav } from './components/Nav';
import { SleepCard } from './features/playback/presentation/SleepTimer';
import { ScanDone } from './features/catalog/presentation/ScanDone';
import { WhatsNew } from './components/WhatsNew';
import { PostPopup } from './components/PostPopup';
import { FeedbackReplyModal, FloatingSupportFeedbackDock, SupportDecisionModal, SupporterThankYouModal, SupportPopupModal, ThemePreviewBar } from './features/sync/presentation/SyncPanels';
import { Button, PageLoader, Zone } from './components/ui';
import { confirmIspRefresh, dismissIspPrompt, dismissOutsideBd, init, registerProgressSyncHook, triggerRebuildFromSync } from './lib/engine';
import { checkDeviceBan, getDeviceId, initSync, pushSyncNow, registerSyncRebuild, useSyncState } from './lib/sync';
import { applyUpdateNow, initUpdater } from './lib/updater';
import { useKeepPlace } from './lib/keepPlace';
import { initBgMusic, setBgMusicRoute } from './lib/bgMusic';
import { t, useLang } from './lib/i18n';
import { openUrl } from './lib/native';
import { setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { backTaken, exitApp, guardBack, onBack } from './lib/native';
import { isAndroid, isTV } from './lib/platform';
import { settings } from './lib/settings';
import { useStore } from './lib/store';
import { Home } from './features/catalog/presentation/HomePage';
import { Onboarding } from './features/catalog/presentation/OnboardingPage';
const Browse = lazy(() => pageFile(() => import('./features/catalog/presentation/BrowsePage').then((m) => ({ default: m.Browse }))));
const TitlePage = lazy(() => pageFile(() => import('./features/catalog/presentation/TitlePage').then((m) => ({ default: m.TitlePage }))));
const Search = lazy(() => pageFile(() => import('./features/catalog/presentation/SearchPage').then((m) => ({ default: m.Search }))));
const SettingsPage = lazy(() => pageFile(() => import('./features/settings/presentation/SettingsPage').then((m) => ({ default: m.SettingsPage }))));
const MyVideosPage = lazy(() => pageFile(() => import('./features/local/presentation/MyVideosPage').then((m) => ({ default: m.MyVideosPage }))));
const CustomizePage = lazy(() => pageFile(() => import('./features/settings/presentation/CustomizePage').then((m) => ({ default: m.CustomizePage }))));
const Servers = lazy(() => pageFile(() => import('./features/catalog/presentation/ServersPage').then((m) => ({ default: m.Servers }))));
const MyList = lazy(() => pageFile(() => import('./features/catalog/presentation/MyListPage').then((m) => ({ default: m.MyList }))));
const Files = lazy(() => pageFile(() => import('./features/catalog/presentation/FilesPage').then((m) => ({ default: m.Files }))));
const Live = lazy(() => pageFile(() => import('./features/live_tv/presentation/LivePage').then((m) => ({ default: m.Live }))));
const Player = lazy(() => pageFile(() => import('./features/playback/presentation/PlayerPage').then((m) => ({ default: m.Player }))));
const DownloadsPage = lazy(() => pageFile(() => import('./features/downloads/presentation/DownloadsPage').then((m) => ({ default: m.DownloadsPage }))));

function Shell() {
  const nav = useNavigate();
  // which website link to show/share (janalabd.cv, or workers.dev if the domain stops answering): checked
  // in the background a little after start, at most twice a day
  useEffect(() => {
    const id = window.setTimeout(() => void refreshSiteLink(), 8000);
    return () => clearTimeout(id);
  }, []);
  // Android "Open with Janala" on a video: play it (at start, and when the app comes back to the front)
  useEffect(() => {
    let gone = false;
    const check = async () => {
      const v = await takeIncomingVideo();
      if (!v || gone) return;
      const mf = await mediaFileOf(v);
      const { setPlayback } = await import('./features/playback/presentation/PlayerPage');
      setPlayback({ file: mf, alternatives: [], title: niceName(v.name), label: niceName(v.name), progressKey: progressKeyOf(v.id) });
      nav('/play');
    };
    void check();
    const onVis = () => {
      if (document.visibilityState === 'visible') void check();
    };
    document.addEventListener('visibilitychange', onVis);
    return () => {
      gone = true;
      document.removeEventListener('visibilitychange', onVis);
    };
  }, [nav]);
  const loc = useLocation();
  useKeepPlace();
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
    registerSyncRebuild(triggerRebuildFromSync);
    registerProgressSyncHook(() => {
      pushSyncNow();
    });
    initSync();
    initUpdater();
    initBgMusic();
    // safety net: if the remote's cursor is ever lost (its button vanished with a page), the next
    // arrow key brings it back to the side menu instead of doing nothing
    const lost = (e: KeyboardEvent) => {
      if (!isTV() || !/^Arrow/.test(e.key) || document.querySelector('.is-focused')) return;
      const a = document.activeElement as HTMLElement | null;
      if (a && /^(INPUT|TEXTAREA|SELECT)$/.test(a.tagName)) return; // typing: arrows move the text cursor
      if (/^#\/(play|live)/.test(location.hash)) return; // full-screen players handle their own keys
      // Samsung: after OK opened a page (Customize from Settings…) the button that had the cursor is gone and
      // nothing moved at all. Any arrow now brings the cursor back (side menu; the page's own first item if it has one)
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
      if (backTaken()) return; // e.g. live TV in full screen: Back only leaves full screen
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
        // TV: after leaving a full-screen page (Live TV, player, a movie) the cursor sits in the side menu, visible
        if (isTV())
          setTimeout(() => {
            if (document.querySelector('.is-focused')) return;
            try {
              setFocus('NAV');
            } catch {
              /* no side menu here */
            }
          }, 400);
      };
      // a page opened from another page (Customize from Settings, See all, a server's files, Downloads…):
      // RETURN goes back to where you came from. Only the side-menu pages send the remote to the menu first.
      const menuPage = /^#\/(search|browse\/(movies|series)|live|mylist|myvideos|servers|settings)?(\?.*)?$/.test(location.hash || '#/');
      if (isTV() && !inMenu && !fullScreen && menuPage) {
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
    setBgMusicRoute(loc.pathname);
  }, [loc.pathname]);

  useEffect(() => {
    document.documentElement.lang = settings.get().lang;
  });

  const syncState = useSyncState();
  const splashEl = splash !== 'off' ? <Splash leaving={splash === 'leaving'} /> : null;
  if (syncState.deviceBanned) {
    return <DeviceBannedScreen />;
  }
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
      <IspChangeModal hidden={fullscreen} />
      <OutsideBdModal hidden={fullscreen} />
      <SupportPopupModal hidden={fullscreen || loc.pathname.startsWith('/live')} />
      <SupporterThankYouModal hidden={fullscreen || loc.pathname.startsWith('/live')} />
      <SupportDecisionModal hidden={fullscreen || loc.pathname.startsWith('/live')} />
      <FeedbackReplyModal hidden={fullscreen || loc.pathname.startsWith('/live')} />
      <FloatingSupportFeedbackDock
        hidden={fullscreen || isTV() || loc.pathname.startsWith('/watch') || loc.pathname.startsWith('/live')}
      />
      <ThemePreviewBar />
      <SleepCard />
      <main className={fullscreen ? '' : 'pb-[calc(5.5rem+env(safe-area-inset-bottom))] md:pb-0 md:pl-[4.75rem]'}>
        <Suspense
          fallback={<div data-page-loader><PageLoader /></div>}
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
          <Route path="/downloads" element={<DownloadsPage />} />
          <Route path="/servers" element={<Servers />} />
          <Route path="/files/:id" element={<Files />} />
          <Route path="/settings" element={<SettingsPage />} />
          <Route path="/customize" element={<CustomizePage />} />
          <Route path="/myvideos" element={<MyVideosPage />} />
        </Routes>
        </div>
        </Suspense>
      </main>
      {!fullscreen && <BottomNav />}
      {!fullscreen && <UpdateBar />}
      {toast && (
        <div
          key={toast.id}
          className={`pointer-events-none fixed bottom-[calc(5.25rem+env(safe-area-inset-bottom))] left-1/2 z-[100] max-w-[88vw] -translate-x-1/2 select-none truncate rounded-full px-4 py-2 text-xs font-semibold shadow-2xl ring-1 ring-white/15 backdrop-blur-xl md:bottom-6 ${
            toast.kind === 'err' ? 'bg-red-600/95 text-white' : 'bg-zinc-900/95 text-zinc-100'
          }`}
        >
          {toast.text}
        </div>
      )}
    </div>
  );
}

const BAN_TELEGRAM_URL = 'https://t.me/+81JRX2cBNJFhNWM1';

/** Full-screen lock screen shown when Admin restricts a device. */
function DeviceBannedScreen() {
  const bn = useLang() === 'bn';
  const [checking, setChecking] = useState(false);
  const [copied, setCopied] = useState(false);
  const id = getDeviceId();
  return (
    <div className="fixed inset-0 z-[9999] flex items-center justify-center bg-[#07070a] p-5 text-white">
      <div className="w-full max-w-md overflow-hidden rounded-3xl bg-ink-900 shadow-2xl ring-1 ring-red-500/50">
        <div className="h-1.5 w-full bg-gradient-to-r from-red-600 via-amber-500 to-red-600" />
        <div className="space-y-4 p-6 text-center">
          <div className="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-red-500/15 text-3xl ring-1 ring-red-500/40">
            🚫
          </div>
          <h2 className="text-xl font-black text-white">
            {bn ? 'এই ডিভাইসটি ব্লক করা হয়েছে' : 'This Device Has Been Blocked'}
          </h2>
          <p className="text-sm leading-relaxed text-white/75">
            {bn
              ? 'ভুয়া পেমেন্ট তথ্য অথবা অশালীন আচরণের কারণে অ্যাডমিন এই ডিভাইসে জানালা অ্যাপ ব্যবহার করা বন্ধ করে দিয়েছেন। এটি ভুলবশত হয়ে থাকলে নিচের টেলিগ্রাম গ্রুপে আপনার ডিভাইস আইডি সহ যোগাযোগ করুন।'
              : 'Access to Janala has been restricted on this device by the admin due to a fake payment submission or inappropriate behavior. If you believe this was a mistake, please contact us on Telegram with your Device ID below.'}
          </p>
          <div className="flex items-center justify-between gap-2 rounded-xl bg-black/50 px-3.5 py-2.5 ring-1 ring-white/10">
            <div className="min-w-0 text-left">
              <div className="text-[10px] font-bold uppercase tracking-wider text-white/45">
                {bn ? 'আপনার ডিভাইস আইডি' : 'Your Device ID'}
              </div>
              <div className="truncate font-mono text-sm font-bold tracking-wider text-white/90">{id}</div>
            </div>
            <button
              type="button"
              onClick={() => {
                navigator.clipboard?.writeText(id).catch(() => {});
                setCopied(true);
                setTimeout(() => setCopied(false), 1800);
              }}
              className="shrink-0 rounded-lg bg-white/10 px-2.5 py-1.5 text-xs font-bold text-white hover:bg-white/20"
            >
              {copied ? (bn ? 'কপি হয়েছে ✓' : 'Copied ✓') : bn ? 'কপি' : 'Copy'}
            </button>
          </div>
          <a
            href={BAN_TELEGRAM_URL}
            target="_blank"
            rel="noreferrer"
            className="flex w-full items-center justify-center gap-2 rounded-xl bg-[#229ED9]/20 px-4 py-2.5 text-xs font-extrabold text-[#38bdf8] ring-1 ring-[#38bdf8]/40 transition hover:bg-[#229ED9]/30"
          >
            ✈️ {bn ? 'টেলিগ্রাম গ্রুপে যোগাযোগ করুন' : 'Contact Support on Telegram'}
          </a>
          <div className="flex items-center justify-center gap-2 pt-1">
            <Button
              variant="glass"
              className="text-xs"
              onPress={() => settings.set({ lang: bn ? 'en' : 'bn' })}
            >
              {bn ? 'EN' : 'বাংলা'}
            </Button>
            <Button
              autoFocus
              variant="primary"
              className="text-xs"
              onPress={async () => {
                setChecking(true);
                await checkDeviceBan();
                setChecking(false);
              }}
            >
              {checking ? '…' : bn ? 'আবার চেক করুন' : 'Check Again'}
            </Button>
          </div>
        </div>
      </div>
    </div>
  );
}

/** Shown when the user moves to a new ISP whose previous servers do not respond:
 *  asks before scanning so normal opens stay instant and lag-free. */
function IspChangeModal({ hidden = false }: { hidden?: boolean }) {
  const bn = useLang() === 'bn';
  const prompt = useStore((s) => s.ispChangePrompt);
  useEffect(() => {
    if (!prompt || hidden) return;
    return guardBack(() => (dismissIspPrompt(), true));
  }, [prompt, hidden]);
  if (!prompt || hidden) return null;
  const ispLabel = prompt.isp ? ` (${prompt.isp})` : '';
  return (
    <div className="fixed inset-0 z-[97] flex items-center justify-center bg-black/80 p-4" onClick={dismissIspPrompt}>
      <Zone trap className="jl-modal w-full max-w-md overflow-hidden rounded-3xl bg-ink-900 shadow-2xl ring-1 ring-amber-400/40">
        <div onClick={(e) => e.stopPropagation()}>
          <div className="h-1.5 w-full" style={{ background: 'linear-gradient(90deg,#f59e0b,#10b981,#e50914)' }} />
          <div className="space-y-4 p-5">
            <div className="flex items-start gap-3">
              <div className="grid h-11 w-11 shrink-0 place-items-center rounded-2xl bg-amber-500/15 text-xl ring-1 ring-amber-400/35">
                🌐
              </div>
              <div className="min-w-0">
                <h3 className="text-base font-extrabold text-white">
                  {bn ? 'নতুন ইন্টারনেট (ISP) পাওয়া গেছে' : 'New Internet (ISP) Detected'}
                </h3>
                {prompt.isp ? <p className="mt-0.5 truncate text-xs font-semibold text-amber-300">{prompt.isp}</p> : null}
              </div>
            </div>
            <p className="text-sm leading-relaxed text-white/75">
              {bn
                ? `আপনি নতুন ইন্টারনেটে${ispLabel} যুক্ত হয়েছেন — আগের সার্ভারগুলো এই নেটওয়ার্কে নাও চলতে পারে। এই ISP-র চালু সার্ভার ও লাইভ টিভি কানেক্ট করতে একবার রিফ্রেশ করে নিন।`
                : `You switched to a new internet network${ispLabel} — your previous servers may not respond here. Refresh once to connect the working servers & Live TV for this ISP.`}
            </p>
            <div className="flex items-center gap-2.5 pt-1">
              <Button autoFocus variant="primary" className="flex-1 text-sm" onPress={() => void confirmIspRefresh()}>
                🔄 {bn ? 'এখনই রিফ্রেশ করুন' : 'Refresh Now'}
              </Button>
              <Button variant="glass" className="text-sm text-white/70" onPress={dismissIspPrompt}>
                {bn ? 'পরে' : 'Later'}
              </Button>
            </div>
          </div>
        </div>
      </Zone>
    </div>
  );
}

/** One-time friendly notice when connecting from outside Bangladesh:
 *  explains that BDIX/FTP servers only work on Bangladeshi ISPs, while My Videos & custom servers still work anywhere. */
function OutsideBdModal({ hidden = false }: { hidden?: boolean }) {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const country = useStore((s) => s.outsideBdCountry);
  useEffect(() => {
    if (!country || hidden) return;
    return guardBack(() => (dismissOutsideBd(), true));
  }, [country, hidden]);
  if (!country || hidden) return null;
  const localOk = canPickFiles();
  return (
    <div className="fixed inset-0 z-[96] flex items-center justify-center bg-black/80 p-4" onClick={dismissOutsideBd}>
      <Zone trap className="jl-modal w-full max-w-md overflow-hidden rounded-3xl bg-ink-900 shadow-2xl ring-1 ring-emerald-400/40">
        <div onClick={(e) => e.stopPropagation()}>
          <div className="h-1.5 w-full" style={{ background: 'linear-gradient(90deg,#10b981,#f59e0b,#e50914)' }} />
          <div className="space-y-4 p-5">
            <div className="flex items-start gap-3">
              <div className="grid h-11 w-11 shrink-0 place-items-center rounded-2xl bg-emerald-500/15 text-xl ring-1 ring-emerald-400/35">
                🇧🇩
              </div>
              <div className="min-w-0 flex-1">
                <h3 className="text-base font-extrabold text-white">
                  {bn ? 'বাংলাদেশের বাইরে থেকে সংযুক্ত' : 'Connecting from Outside Bangladesh'}
                </h3>
                <p className="mt-0.5 text-xs font-semibold text-emerald-300">
                  {bn ? `শনাক্তকৃত অঞ্চল: ${country}` : `Detected region: ${country}`}
                </p>
              </div>
              <Button variant="glass" className="px-2.5 py-1 text-xs" onPress={() => settings.set({ lang: bn ? 'en' : 'bn' })}>
                {bn ? 'EN' : 'বাংলা'}
              </Button>
            </div>
            <p className="text-sm leading-relaxed text-white/80">
              {bn
                ? 'জানালার অটোমেটিক BDIX/FTP মুভি ও সিরিজ সার্ভারগুলো শুধু বাংলাদেশের ইন্টারনেট (ISP) নেটওয়ার্কে চলে। তাই দেশের বাইরে থেকে এই FTP সার্ভারগুলো লোড হবে না।'
                : "Janala's automatic BDIX/FTP movie & series servers only work on Bangladeshi ISP networks, so those FTP servers won't load from outside Bangladesh."}
            </p>
            <div className="rounded-2xl bg-white/5 p-3.5 text-xs leading-relaxed text-white/75 ring-1 ring-white/10">
              <div className="font-bold text-white">
                {bn ? 'দেশের বাইরে যেভাবে জানালা ব্যবহার করবেন:' : 'What you can still use outside Bangladesh:'}
              </div>
              <ul className="mt-1.5 list-disc space-y-1 pl-4">
                <li>
                  {bn
                    ? '📁 আমার ভিডিও — আপনার ফোন বা পিসির নিজের মুভি/সিরিজ ফাইল (সাবটাইটেলসহ) জানালার প্লেয়ারে দেখতে পারবেন।'
                    : '📁 My Videos — play movies & series stored on your device with subtitles in Janala’s player.'}
                </li>
                <li>
                  {bn
                    ? '🌐 নিজস্ব সার্ভার / M3U — Servers থেকে আপনার নিজের Emby, Jellyfin, FTP বা IPTV লিংক যোগ করে চালাতে পারবেন।'
                    : '🌐 Own Server / M3U — add your own Emby, Jellyfin, FTP or IPTV playlist in Servers.'}
                </li>
              </ul>
            </div>
            <div className="flex flex-wrap items-center gap-2.5 pt-1">
              {localOk && (
                <Button
                  autoFocus
                  variant="primary"
                  className="flex-1 text-sm"
                  onPress={() => {
                    dismissOutsideBd();
                    nav('/myvideos');
                  }}
                >
                  📁 {bn ? 'আমার ভিডিও খুলুন' : 'Open My Videos'}
                </Button>
              )}
              <Button autoFocus={!localOk} variant={localOk ? 'glass' : 'primary'} className={localOk ? 'text-sm text-white/80' : 'flex-1 text-sm'} onPress={dismissOutsideBd}>
                {bn ? 'ঠিক আছে' : 'Got it'}
              </Button>
            </div>
          </div>
        </div>
      </Zone>
    </div>
  );
}

/** "A new Janala is ready": reload (PC); on Android the new APK downloads inside the app with a
 *  progress bar, then Android's own install screen opens. Older APKs without that (or no internet
 *  on the way) fall back to the browser download. Phone, Android TV and the PC hub all use this card. */
type ApkUpdate = {
  download(o: { url: string }): Promise<{ path: string }>;
  install(): Promise<{ needsPermission: boolean }>;
  addListener(e: 'progress', f: (p: { percent: number }) => void): Promise<{ remove(): Promise<void> | void }>;
};
// Registered once at module scope and returned synchronously — never return a Capacitor Proxy from an `async`
// function, because JS reads `.then` during Promise resolution and triggers `"ApkUpdate.then()" is not implemented`
// while hanging `await` forever.
const ApkUpdater = registerPlugin<ApkUpdate>('ApkUpdate');
function getApkUpdater(): ApkUpdate | null {
  if (!isAndroid() || !Capacitor.isPluginAvailable('ApkUpdate')) return null; // APKs before 0.16 don't have it
  return ApkUpdater;
}
function UpdateBar() {
  const bn = useLang() === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  const ui = useStore((s) => s.uiUpdateReady);
  const natWaiting = useStore((s) => s.nativeUpdate);
  const nat = ui ? undefined : natWaiting;
  const [hidden, setHidden] = useState(false);
  const [pct, setPct] = useState<number | null>(null);
  const [ready, setReady] = useState(false);
  const [perm, setPerm] = useState(false);
  const [browser, setBrowser] = useState(false);
  const [stuck, setStuck] = useState(false);
  const [copied, setCopied] = useState(false);
  /** what went wrong with the in-app download (shown on the card, then the browser takes over) */
  const [err, setErr] = useState<string | null>(null);
  const asked = useStore((s) => s.updateAsked);
  useEffect(() => {
    if (asked) setHidden(false); // "Check for updates" in Settings brings back a card hidden with "Later"
  }, [asked]);
  if (hidden || (!ui && !nat)) return null;
  // both waiting: first the quick one (the new version is already downloaded); the APK card after

  async function install() {
    const p = getApkUpdater();
    if (!p) return viaBrowser();
    try {
      const r = await p.install();
      setPerm(r.needsPermission); // first time: Android asks to allow installs from Janala, then tap again
    } catch (e) {
      setErr(String((e as Error)?.message ?? e).slice(0, 120));
      viaBrowser();
    }
  }
  function viaBrowser() {
    setPct(null);
    setBrowser(true);
    setStuck(false);
    let left = false;
    const gone = () => document.visibilityState === 'hidden' && (left = true);
    document.addEventListener('visibilitychange', gone);
    openUrl(nat!.url);
    // the app never went to the background = no browser opened (TV boxes often have none)
    window.setTimeout(() => {
      document.removeEventListener('visibilitychange', gone);
      if (!left && isAndroid()) setStuck(true);
    }, 3000);
  }
  function copyLink() {
    const u = nat!.url;
    const ta = document.createElement('textarea');
    ta.value = u;
    document.body.appendChild(ta);
    ta.select();
    try {
      document.execCommand('copy');
    } catch {
      /* not allowed */
    }
    ta.remove();
    navigator.clipboard?.writeText(u).catch(() => {});
    setCopied(true);
  }
  async function update() {
    if (!nat) return applyUpdateNow();
    setErr(null);
    // decided right away, inside the tap: Android only opens a link straight from a tap
    const p = nat.kind === 'android' ? getApkUpdater() : null;
    if (!p) return viaBrowser();
    setPct(-1); // the card answers the tap at once ("downloading…")
    let moved = false;
    // nothing at all after 20 s (blocked download, no internet): use the browser instead
    const guard = window.setTimeout(() => {
      if (moved) return;
      setErr(L('The download did not start.', 'ডাউনলোড শুরু হলো না।'));
      viaBrowser();
    }, 20000);
    try {
      const h = await p.addListener('progress', (e) => {
        moved = true;
        setPct(e.percent);
      });
      await p.download({ url: nat.url });
      moved = true;
      void h.remove();
      setPct(100);
      setReady(true);
      await install();
    } catch (e) {
      moved = true;
      setErr(String((e as Error)?.message ?? e).slice(0, 120));
      viaBrowser();
    } finally {
      clearTimeout(guard);
    }
  }

  const busy = !!nat && pct !== null && !ready; // the 'Janala has been updated' card always has its Show now button
  const title = !nat
    ? L('Janala has been updated ✨', 'জানালা আপডেট হয়েছে ✨')
    : ready
      ? L('Ready to install', 'ইনস্টলের জন্য তৈরি')
      : busy
        ? L('Downloading the update', 'আপডেট নামানো হচ্ছে')
        : L(`New version${nat.to ? ' ' + nat.to : ''} available`, `নতুন ভার্সন${nat.to ? ' ' + nat.to : ''} এসেছে`);
  const sub = !nat
    ? L('Tap to see the new version now.', 'নতুন ভার্সন এখনই দেখতে চাপুন।')
    : perm
      ? L('Allow installs from Janala in the screen that opened, then tap Install again.', 'যে পেজটা খুলেছে সেখানে Janala-কে অনুমতি দিন, তারপর আবার "ইনস্টল" চাপুন।')
      : stuck
        ? L('No browser opened on this device. Copy the link and open it in a browser, or download from ' + siteHost() + ' on a phone or PC.', 'এই ডিভাইসে ব্রাউজার খোলেনি। লিংকটা কপি করে ব্রাউজারে খুলুন, অথবা ফোন/PC থেকে ' + siteHost() + ' থেকে নামান।')
        : browser
        ? L('The download opened in your browser. When it finishes, open the file and tap Install. Nothing opened? Get it from ' + siteHost(), 'ব্রাউজারে ডাউনলোড শুরু হয়েছে। শেষ হলে ফাইলটা খুলে Install চাপুন। কিছু না খুললে ' + siteHost() + ' থেকে নামান।')
        : ready
          ? L('Android will ask you to confirm. Your servers and lists stay as they are.', 'Android একবার নিশ্চিত করতে বলবে। সার্ভার আর তালিকা যেমন আছে তেমনই থাকবে।')
          : busy
            ? (pct! >= 0 ? `${pct}%` : '…') + L(' · keep Janala open', ' · জানালা খোলা রাখুন')
            : nat.kind === 'pc'
              ? L('Download the new Janala Hub and run it in place of the old one.', 'নতুন Janala Hub নামিয়ে পুরনোটার জায়গায় চালান।')
              : L('New player look and fixes. Your servers and lists stay as they are.', 'নতুন প্লেয়ার আর অনেক ঠিকঠাক। সার্ভার আর তালিকা যেমন আছে তেমনই থাকবে।');
  const action = !nat ? L('Show now', 'এখনই দেখুন') : ready ? L('Install', 'ইনস্টল') : browser ? L('Try again', 'আবার চেষ্টা') : L('Update', 'আপডেট');

  return (
    <Zone className="fixed bottom-[calc(6rem+env(safe-area-inset-bottom))] left-1/2 z-40 w-[min(30rem,calc(100vw-1.5rem))] -translate-x-1/2 animate-toastIn overflow-hidden rounded-3xl bg-ink-900/95 shadow-2xl ring-1 ring-white/15 backdrop-blur md:bottom-6">
      <div className="flex items-start gap-3.5 p-4 pb-3">
        <div className="grid h-12 w-12 shrink-0 place-items-center rounded-2xl bg-gradient-to-br from-brand to-red-800 shadow-lg shadow-brand/30">
          <svg viewBox="0 0 24 24" className="h-6 w-6 text-white" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
            {nat ? <path d="M12 4v11m0 0l-4.5-4.5M12 15l4.5-4.5M5 20h14" /> : <path d="M5 12.5l4.5 4.5L19 7.5" />}
          </svg>
        </div>
        <div className="min-w-0 flex-1 pt-0.5">
          <p className="text-[15px] font-bold leading-snug text-white">{title}</p>
          <p className="mt-1 text-[13px] leading-relaxed text-white/60">{sub}</p>
          {err && <p className="mt-1 text-[12px] leading-snug text-amber-300/90">{L('In-app download stopped', 'অ্যাপের ভেতরে নামানো থেমেছে')}: {err}</p>}
        </div>
      </div>
      {busy && (
        <div className="mx-4 mb-3 h-1.5 overflow-hidden rounded-full bg-white/10">
          <div className="h-full rounded-full bg-brand transition-[width] duration-300" style={{ width: `${Math.max(3, pct! < 0 ? 30 : pct!)}%` }} />
        </div>
      )}
      <div className="flex justify-end gap-2 px-4 pb-4">
        <Button variant="glass" onPress={() => setHidden(true)} className="whitespace-nowrap rounded-xl px-4 py-2.5 text-sm text-white/80 ring-1 ring-white/15">
          {busy ? L('Hide', 'লুকান') : L('Later', 'পরে')}
        </Button>
        {stuck && (
          <Button variant="glass" onPress={copyLink} className="whitespace-nowrap rounded-xl px-4 py-2.5 text-sm">
            {copied ? L('Copied ✓', 'কপি হয়েছে ✓') : L('Copy link', 'লিংক কপি')}
          </Button>
        )}
        {/* the browser, any time: some phones block downloads inside apps */}
        {nat?.kind === 'android' && !busy && !ready && !browser && (
          <Button variant="glass" onPress={viaBrowser} className="whitespace-nowrap rounded-xl px-4 py-2.5 text-sm">
            {L('Browser', 'ব্রাউজারে')}
          </Button>
        )}
        {!busy && (
          <Button autoFocus={isTV()} variant="danger" onPress={() => (ready ? install() : update())} className="whitespace-nowrap rounded-xl px-6 py-2.5 text-sm font-bold">
            {action}
          </Button>
        )}
      </div>
    </Zone>
  );
}

export function App() {
  return (
    <ErrorBoundary>
      <HashRouter>
        <Shell />
      </HashRouter>
    </ErrorBoundary>
  );
}
