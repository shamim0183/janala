# Janala — where things stand (2 Dec 2026)

Read this first in a new Claude chat.

## Live
- Site + downloads + auto-update: https://janala.janala-bd.workers.dev (web 0.2.41, Android APK level 5 = 0.5.0, Windows exe, Mac zip)
- Directory + online Stremio addon: https://janala-directory.janala-bd.workers.dev/stremio/manifest.json (v1.3.0)
- D1 database `janala` (69e52423-7ce9-4bfc-a6f6-6e3650cb24f5): servers, reach, addon_titles/addon_streams (~370 Taltola titles), addon_channels (empty yet)
- Addon submitted to stremio-addons.net (pending review). Official Stremio publish (stremio.github.io/stremio-publish-addon) said "too many addons published" — retry.

## Done today
- Android: VLC-engine player (JanalaVlcActivity, libvlc-all 3.6.0, ARM only), ExoPlayer fallback; permanent signing key; APK served in 20 MiB parts by site/src/worker.js
- Phones + PCs share catalog and live TV channels with the online addon (apps/web/src/lib/shelf.ts, apps/hub/src/shelf.ts)
- Addon: IMDb (tt) stream lookup, live TV catalog (shown only once channels exist), video-only filter
- Home: pin rows in Settings ("Home-এ সবার ওপরে"), learned row order
- Stricter IMDb matching; site guides for Stremio, Mac, iPhone, Samsung/LG

## Next
1. Live TV on the home ISP: channels list but don't play in the browser — find out why (format? .ts/UDP? expiring tokens?) and fix; then they reach the Stremio live TV catalog.
2. Samsung TV app: USB install is impossible (Samsung blocks .wgt over USB). Do a one-time Developer Mode network install with the user (need TV model), or recommend an Android TV stick.
3. Retry official Stremio publish; watch stremio-addons.net review.
