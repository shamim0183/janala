/**
 * Auto-update for every Janala:
 *  • Android phone / TV : downloads the new app bundle in the background, switches on next launch
 *  • PC app (hub)        : the hub itself keeps the UI fresh (apps/hub/src/updater.ts); here we
 *                          only offer "reload" when it has a newer UI ready
 *  • When the installed APK / exe itself is too old for the newest features, show a notice.
 */
import { APP_VERSION, UPDATE_BASE, vnum, type VersionInfo } from './version';
import { isAndroid, platform } from './platform';
import { useStore } from './store';

// version.json is a free static file (no database), so asking hourly costs nothing
const CHECK_EVERY = 3600_000;

async function latest(): Promise<VersionInfo | null> {
  try {
    const r = await fetch(`${UPDATE_BASE}/app/version.json?t=${Date.now()}`, { cache: 'no-store' });
    return r.ok ? ((await r.json()) as VersionInfo) : null;
  } catch {
    return null;
  }
}

/** the installed APK's version name, e.g. "0.11.0"; null off Android */
export async function nativeVersion(): Promise<string | null> {
  if (!isAndroid()) return null;
  try {
    const { CapacitorUpdater } = await import('@capgo/capacitor-updater');
    return (await CapacitorUpdater.current()).native || null;
  } catch {
    return null;
  }
}

/** the installed APK's level (the minor number of its version: 0.11.0 → 11); 99 off Android */
export async function nativeLevel(): Promise<number> {
  if (!isAndroid()) return 99;
  try {
    const { CapacitorUpdater } = await import('@capgo/capacitor-updater');
    return Number(((await CapacitorUpdater.current()).native || '0.0.0').split('.')[1]) || 0;
  } catch {
    return 0;
  }
}

/** a downloaded Android bundle waiting for the next start (the bar can switch to it at once) */
let readyBundle: string | null = null;

/** "Show now": switch to the downloaded version immediately (Android), or reload (PC) */
export async function applyUpdateNow() {
  if (isAndroid() && readyBundle) {
    try {
      const { CapacitorUpdater } = await import('@capgo/capacitor-updater');
      await CapacitorUpdater.set({ id: readyBundle }); // reloads the app on the new version
      return;
    } catch {
      /* fall through */
    }
  }
  location.reload();
}

async function androidUpdate(v: VersionInfo) {
  const { CapacitorUpdater } = await import('@capgo/capacitor-updater');
  const cur = await CapacitorUpdater.current();
  const nativeLevel = Number((cur.native || '0.0.0').split('.')[1]) || 0;
  if (nativeLevel < v.android.level) useStore.setState({ nativeUpdate: { url: v.android.url, kind: 'android', to: `0.${v.android.level}` } });
  if (nativeLevel < v.minNative) return; // this APK is too old for the new bundle → needs a new APK
  const running = cur.bundle.version === 'builtin' ? APP_VERSION : cur.bundle.version;
  if (vnum(v.version) <= vnum(running)) return;
  const b = await CapacitorUpdater.download({ url: `${UPDATE_BASE}/app/bundle.zip?v=${v.version}`, version: v.version });
  await CapacitorUpdater.next({ id: b.id }); // used the next time Janala starts…
  readyBundle = b.id;
  useStore.setState({ uiUpdateReady: true }); // …or right now from the "updated — show now" bar
  // …or as soon as the viewer leaves the app (Home button, another app): Android keeps apps in
  // memory for days, so "the next start" could be far away. Switching while it's out of sight means
  // they come back to the new version without noticing a reload.
  if (!switchOnLeave) {
    switchOnLeave = true;
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'hidden' && readyBundle && !playing()) void applyUpdateNow();
    });
  }
}
let switchOnLeave = false;
/** never switch versions under a running video (picture-in-picture, the native player on top) */
const playing = () => location.hash.startsWith('#/play') || !!document.querySelector('video:not([muted])');

async function hubUpdate(v: VersionInfo) {
  const r = await fetch('/hub-info').then((x) => x.json() as Promise<{ level?: number; webVersion?: string }>).catch(() => null);
  if (!r) return;
  if ((r.level ?? 1) < v.hub.level) useStore.setState({ nativeUpdate: { url: v.hub.url, kind: 'pc' } });
  // the hub downloaded a newer UI than the one on screen → offer a reload
  if (r.webVersion && vnum(r.webVersion) > vnum(APP_VERSION)) useStore.setState({ uiUpdateReady: true });
}

export async function checkForUpdates() {
  try {
    const sf = JSON.parse(localStorage.getItem('janala:safety-flags') || '{}') as { pauseUpdates?: boolean; pauseNormalUpdates?: boolean };
    if (sf.pauseUpdates || sf.pauseNormalUpdates) return;
  } catch {
    /* ignore */
  }
  const v = await latest();
  if (!v) return;
  try {
    if (isAndroid()) await androidUpdate(v);
    else if (platform() === 'hub') await hubUpdate(v);
  } catch {
    /* never let updates break the app */
  }
}

/**
 * Settings → "Check for updates": asks right now on every kind of Janala and says what it found.
 *  'new'     an update card is showing (Android / PC), or the TV / browser will start the new version
 *  'latest'  this is the newest
 *  'offline' couldn't ask
 */
export async function checkNow(): Promise<'new' | 'latest' | 'offline'> {
  const v = await latest();
  if (!v) return 'offline';
  useStore.setState({ updateAsked: Date.now() });
  const p = platform();
  try {
    if (p === 'android') {
      await androidUpdate(v);
      const s = useStore.getState();
      return s.nativeUpdate || s.uiUpdateReady ? 'new' : 'latest';
    }
    if (p === 'hub') {
      await hubUpdate(v);
      const s = useStore.getState();
      return s.nativeUpdate || s.uiUpdateReady ? 'new' : 'latest';
    }
  } catch {
    return 'offline';
  }
  // Samsung / LG (their loader runs the newest copy from the website) and the browser: compare with
  // the version on screen; if newer, note it for the loader and start it with a reload
  const tv = (window as Window & { __janalaTv?: { running: string } }).__janalaTv;
  const running = tv?.running ?? APP_VERSION;
  if (vnum(v.version) <= vnum(running)) return 'latest';
  if (tv && (p === 'tizen' || p === 'webos')) {
    try {
      const r = await fetch(`${UPDATE_BASE}/tv/${p}/tv.json?t=${Date.now()}`, { cache: 'no-store' });
      const m = r.ok ? ((await r.json()) as { v: string }) : null;
      if (!m || vnum(m.v) <= vnum(running)) return 'latest';
      localStorage.setItem('janala:tv-remote', JSON.stringify(m));
    } catch {
      return 'offline';
    }
  }
  useStore.setState({ uiUpdateReady: true }); // the card's "Show now" reloads into it
  return 'new';
}

export async function initUpdater() {
  if (isAndroid()) {
    try {
      const { CapacitorUpdater } = await import('@capgo/capacitor-updater');
      await CapacitorUpdater.notifyAppReady(); // tells the updater this bundle works (else it rolls back)
    } catch {
      /* plugin missing in very old APKs */
    }
  }
  setTimeout(checkForUpdates, 8000);
  setInterval(checkForUpdates, CHECK_EVERY);
}
