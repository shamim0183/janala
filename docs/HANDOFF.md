# Janala — latest (17 Dec 2026)

Full, current guide: private repo `shamim0183/janala-server` → `docs/JANALA-PROJECT-GUIDE.md` and `docs/SESSION_HANDOFF.md`.
Every feature ships in **Normal + Next + Together** (owner rule; skill `janala-feature-parity`), Samsung/LG TV included.

## Shipped 17 Dec, second release (Normal PR #102 → main, Next PR #101 → flutter, Next 0.5.56)
- **My videos**: play ANY video file on the device (downloaded movies, camera clips, WhatsApp videos), no BDIX needed (abroad).
  Entry: Settings → My videos, Downloads 📂, empty Home ("Watch a video from this device"), Android "Open with Janala" (Next/Together).
  - Next: `lib/features/local/` (`LocalVideos`, `LocalVideosScreen`). Android picks without copying (`android_file_picker` `copyToCache:false`,
    content:// + lasting grant; media_kit plays content://). VIEW video/* intent → `pendingVideo` on `net.janala.next/update` (tool/patch_android.py).
  - Normal: `lib/localVideos.ts`, `features/local/presentation/MyVideosPage.tsx` (`/myvideos`). Android: `NativePlayer.pickVideo/pickSubtitle`
    (ACTION_OPEN_DOCUMENT), VLC opens content:// via a ParcelFileDescriptor. PC/web: blob: (a Recent entry asks for the same file again, name+size checked);
    browser can't play HEVC/AC3/DTS → message + "Get Janala Next for PC". Hidden on Samsung/LG (no file picker).
  - Progress: Next `lpos:<local:id>` prefs; Normal key `file|local:<id>`. Never synced, never in Continue watching.
- **Own subtitles**: Next player sheet "Load my subtitle file" on any non-live video (BDIX too) + timing ±0.5 s (per video) + size; Normal: 💬 per video in My videos (auto-on).
- Rollback: `stable/2026-12-17b-normal` (b1b1f19), `stable/2026-12-17b-next` (86dc3bd).
- Next phase (planned, not built): Together with ONE person's file streamed P2P (WebRTC data channel, STUN free; TURN relay 1,000 GB/month free, then $0.05/GB → cap + admin GB counter, Duo Pass only).

## Shipped 17 Dec (Normal PR #100 → main, Next PR #99 → flutter, Next 0.5.55)
- Live TV shows only channels that play on the viewer's ISP (device checks in the background, per ASN; switch "also show channels that don't play" in Customize).
- Customize Home & Live TV (Settings, ⚙ on Home): Home rows / Live TV categories on-off, **drag & drop row order**
  (PC/phone: drag ⠿, phone long-press too; TV: OK on ⠿ → ↑ ↓ → OK/Back). Saved per device (`janala:home-order` / `home:order`).
  Logic: `applyOrder` / `moveInList` (Normal `lib/viewPrefs.ts`, Next `lib/ui/view_prefs.dart`, tested).
- Poster cards: year pill + IMDb ★ always visible. Search: count, Movies/Series chips, never "not found" while a search or the title list is still loading
  (Next `Engine.building`). Normal: typo-tolerant core search added when the worker finds < 8.
- Live TV search: channel names prepared once (≈7× faster, same results), debounced typing. TV Back on sub-pages (Customize, See all…) returns to the previous page.
- Rollback snapshots of the state before this release: `stable/2026-12-17-normal`, `stable/2026-12-17-next`.

## Testing notes
- Flutter SDK can't be downloaded in the AI workspace (Google storage blocked): Next relies on PR CI (analyze + test).
- Normal Android test APKs share versionCode 25 with live: uninstall / clear storage before installing one, or the phone keeps the live web code.

---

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
2. Samsung TV app — installed and working on the user's TV (UA43RU7100, 2019, Tizen 5.0 ≈ Chrome 63, 2 GB RAM):
   - Install: TV Developer Mode (Apps → 12345, Host PC IP) + Apps2Samsung (github.com/Apps2Samsung, win-x64.msi) → "Install a file…" → build/tizen zipped as Janala.wgt. USB (userwidget) works only for Samsung-store packages.
   - CI now ships `Janala-Samsung.wgt` (contents at the top level, version = APP_VERSION) and `Janala-LG.ipk` (scripts/package-tv.mjs); the site offers both. A user-made .wgt from the old zip (nested tizen/ folder) opened to a blank screen. Apps2Samsung signs with the user's Samsung-account certificate on first install (that's how newer TVs accept it). config.xml required_version 4.0 → 2018+ TVs.
   - Old-engine fixes (apps/web/postcss.config.js + styles.css `html.lite`): rgb()/inset/min()/max()/:where()/gap fallbacks, aspect-ratio padding fallback, button grid → flex, AbortController polyfill (main.tsx), XHR client on Tizen/webOS (lib/http.ts), Tizen media keys registered.
   - Lite mode (isOldEngine): no background trailers/blur/animations, 6 parallel server checks, scan 1 server at a time, newest 2000 titles per server.
   - TV UX: menu opens pages on focus (not Live/Search), text boxes reachable (FocusWrap), player ← → move between buttons when the bar is shown, seek bar with hold-to-jump-faster, subtitle/audio menu (active = red ✓, cursor = white).
   - Live TV on TV: always full screen, ← → change channel, ↑ ↓ OK show a bottom bar (big categories + compact channel row), RETURN hides it, remembers last channel/category.
   - Voice: 2019 Samsung gives apps no remote mic (VoiceInteraction API is 2021+). Only the Samsung keyboard's own mic (hold 🎤) works; the search page says so. User wants better Bangla/Hindi voice — Android TV stick is the real fix; phone-mic relay was declined (mom has no phone).
   - Open: covers missing on TV (suspect old TLS roots; https→http fallback added + Settings → Connection check — get the user's result). TV app has no auto-update yet (reinstall .wgt each time).
3. Retry official Stremio publish; watch stremio-addons.net review.

## Next 0.5.57: broken / blocky picture on some TVs (17 Dec 2026)

- Report: a TV running Janala Next TV showed a broken, striped, blocky picture on Live TV (the whole video area garbled).
- Cause (most likely): 0.5.54 (#86) set `hwdec=mediacodec,mediacodec-copy,auto-safe` + `hwdec-codecs=all` for every Android
  device. Zero-copy MediaCodec through media_kit's `vo=gpu` and MediaCodec for every codec (incl. interlaced broadcast) is not
  reliable on some TV chips.
- Fix: TVs / low-RAM boxes (`Engine.constrained`) are back on media_kit's own default (`auto-safe`, usual codecs only); phones keep
  zero-copy. New **Compatibility mode** (pref `play:decoder` = `compat` → `hwdec=no`, no lavc speed shortcuts) in Settings → Player
  and in the player's Audio / Subs sheet (switches while playing).
- 0.5.57 also: phones turn upright for a tall video (`_autoOrient()` on `player.stream.height`, once per video; films/wide stay landscape) + rotate button (`Icons.screen_rotation_rounded`) on phones; TV/PC unchanged. Includes #105 (My videos on Home). Customize never marks `my-videos` empty (it is a card, not a shelf).
