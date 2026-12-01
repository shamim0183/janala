import { useEffect, useRef, useSyncExternalStore } from 'react';
import { HashRouter, Route, Routes, useLocation, useNavigate } from 'react-router-dom';
import { BottomNav, SideNav } from './components/Nav';
import { init } from './lib/engine';
import { exitApp, onBack } from './lib/native';
import { settings } from './lib/settings';
import { useStore } from './lib/store';
import { Browse } from './pages/Browse';
import { Home } from './pages/Home';
import { Live } from './pages/Live';
import { Onboarding } from './pages/Onboarding';
import { Player } from './pages/Player';
import { Search } from './pages/Search';
import { Servers } from './pages/Servers';
import { SettingsPage } from './pages/Settings';
import { TitlePage } from './pages/Title';

function Shell() {
  const nav = useNavigate();
  const loc = useLocation();
  const toast = useStore((s) => s.toast);
  const onboarded = useSyncExternalStore(settings.subscribe, () => settings.get().onboarded);
  const fullscreen = loc.pathname.startsWith('/play');

  const navRef = useRef(nav);
  navRef.current = nav;
  useEffect(() => {
    init();
    // registered once for the app's lifetime (re-registering on every page made Back jump several pages)
    return onBack(() => {
      if (location.hash === '#/' || location.hash === '') exitApp();
      else navRef.current(-1);
    });
  }, []);

  useEffect(() => {
    document.documentElement.lang = settings.get().lang;
  });

  if (!onboarded) return <Onboarding />;

  return (
    <div className="min-h-screen">
      {!fullscreen && <SideNav />}
      <main className={fullscreen ? '' : 'pb-20 md:pb-0 md:pl-[4.75rem]'}>
        <Routes>
          <Route path="/" element={<Home />} />
          <Route path="/browse/:id" element={<Browse />} />
          <Route path="/title/:key" element={<TitlePage />} />
          <Route path="/play" element={<Player />} />
          <Route path="/live" element={<Live />} />
          <Route path="/search" element={<Search />} />
          <Route path="/servers" element={<Servers />} />
          <Route path="/settings" element={<SettingsPage />} />
        </Routes>
      </main>
      {!fullscreen && <BottomNav />}
      {toast && (
        <div
          key={toast.id}
          className={`fixed left-1/2 top-5 z-50 -translate-x-1/2 animate-fadeUp rounded-2xl px-5 py-3 text-sm font-semibold shadow-2xl backdrop-blur-xl ${
            toast.kind === 'err' ? 'bg-red-600/90' : 'bg-white/95 text-black'
          }`}
        >
          {toast.text}
        </div>
      )}
    </div>
  );
}

export function App() {
  return (
    <HashRouter>
      <Shell />
    </HashRouter>
  );
}
