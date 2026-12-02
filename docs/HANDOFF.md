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
1. Live TV on the home ISP — fixed in code, needs a real test on the home PC/phone:
   - The panel (10.99.99.99) is fine: /api/channels works, streams are normal HLS (H.264/AAC, CORS *), session lasts ~3 h and is required (403 without it).
   - Cause: Live page listed channels from every saved server, also ones unreachable on this network (other ISP), and "first server wins" picked them → off air. Now only enabled + reachable servers, fastest first; on error: fresh session once → same channel on next server → off air.
   - Autoplay blocked by TV/phone browsers → starts muted with a "tap for sound" button. Bangla-only channel names no longer collapse into one.
   - Channel sharing no longer sends session links to the directory (core `hasPersonalToken`).
   - Stremio live TV still open: the online addon can't use session links. Idea: Hub endpoint /live/<server>/<channel> that 302s to a fresh session URL, used by the local (this PC) addon.
2. Samsung TV app: USB install is impossible (Samsung blocks .wgt over USB). Do a one-time Developer Mode network install with the user (need TV model), or recommend an Android TV stick.
3. Retry official Stremio publish; watch stremio-addons.net review.
