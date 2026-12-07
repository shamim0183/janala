# 2. Samsung / LG TV self-update

## Problem
The Samsung `.wgt` and LG `.ipk` contain the whole web app. Unlike the Android app (Capacitor
updater, `apps/web/src/lib/updater.ts`) they never change until someone re-installs the file with
Apps2Samsung / webOS Dev Manager. So TV users miss every fix.

## Approach: a small loader inside the TV package (keeps AVPlay + remote keys working)
Do **not** point the TV app at the website (`<content src="https://…">`): remote pages lose the
TV's privileged APIs (`webapis.avplay`, `tizen.tvinputdevice`) on many models.

Instead:
1. The packaged `index.html` stays the built-in copy (always works offline).
2. A tiny inline loader runs first:
   - reads `localStorage['janala:tv-bundle']` = `{ version, js: [...], css: [...] }` saved earlier;
   - if present and `version` > built-in `APP_VERSION`, injects those saved CSS/JS (as `<style>` and
     `<script>` text) instead of the packaged ones; otherwise loads the packaged files;
   - sets a watchdog: if the app doesn't call `window.__janalaReady()` within 15 s, clear the
     saved bundle and reload the built-in copy (bad update → automatic rollback).
3. After start-up (in the app, e.g. `lib/updater.ts`, platform `tizen`/`webos`):
   - fetch `${UPDATE_BASE}/app/version.json` (already published by CI for Android);
   - if newer and `minTv` ≤ this package's level, download `app/tv-bundle.json`
     (CI writes it: the built JS/CSS file list) and the files; store them in **IndexedDB**
     (localStorage is ~5 MB; the bundle is ~1.5 MB, keep it in IndexedDB, keep only a pointer in
     localStorage);
   - next launch uses it. Optional "Janala has been updated — show now" bar like Android.
4. Assets (icons, telegram-qr.png, fonts) load from the package; only JS/CSS change. New images go
   to absolute URLs on the website.

## CI
- `scripts/make-site.mjs`: also publish `app/tv-bundle.json` + the hashed JS/CSS under
  `app/tv/` (the site worker serves them; static assets are free).
- `scripts/package-tv.mjs`: inline the loader into `build/tizen/index.html` and
  `build/webos/index.html`; add a `TV_LEVEL` constant (like `ANDROID_LEVEL`) for changes that
  still need a new package (config.xml privileges, icon, app name).

## Tests
- Playwright TV context with a fake `webapis`: first run uses packaged code; after a "newer
  version" is served, second run uses the saved bundle; a broken bundle (throws) rolls back after
  the watchdog; offline start still works.
- Then one real install on the owner's Samsung TV (Tizen 4 era) and LG if available.

After this ships, every later web change reaches TVs without re-installing — including the
announcements popup (plan 1). Ship this **before** plan 1 if TV users should get the popup.
