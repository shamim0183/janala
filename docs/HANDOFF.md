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

# Janala: start here

The full, up-to-date project guide (apps, repos, architecture, build & release routine, known traps,
open items) lives in the owner's **private** repo: `shamim0183/janala-server` → `docs/JANALA-PROJECT-GUIDE.md`.

Quick map of this public repo:
- `main`: Normal Janala (React + Capacitor Android + PC hub + Samsung/LG + website). CI: `.github/workflows/build.yml`.
- `flutter`: Janala Next (Flutter, `apps/flutter`). CI: `.github/workflows/flutter.yml`.
- New APK = bump `apps/web/android/app/build.gradle` versionCode **and** `ANDROID_LEVEL` in `scripts/make-site.mjs`.
- `apps/web/android/` is committed and is the source of truth for native code. Never copy older files over it.

## Website domain: janalabd.cv (17 Dec 2026)

- `site/wrangler.toml` serves the website on `janalabd.cv` and `www.janalabd.cv` (Cloudflare Worker custom domains, free SSL).
  The domain must be an **Active zone on the same Cloudflare account** (nameservers at ola.cv → Cloudflare) **before** this deploys, or the deploy fails.
- Public links (share link, README, SEO canonical/sitemap, install guides) now say `janalabd.cv`.
- **Unchanged on purpose:** `janala.janala-bd.workers.dev` stays live and is still the update address for the web live update
  (`apps/web/src/lib/version.ts`), the PC hub (`apps/hub/src/updater.ts`), Samsung/LG (`scripts/package-tv.mjs`) and update
  manifests (`scripts/make-site.mjs`), so every installed app keeps updating. Backend APIs stay on their own workers.dev
  addresses (CORS is `*`).
- SEO (17 Dec): title/description rewritten (Bangla first, English keywords, no version number so it never goes stale), Open Graph/Twitter with image size, hreflang `bn-BD` + `en` (`?lang=en`, which also switches the title/description), JSON-LD WebSite + Organization + SoftwareApplication + FAQ (no invented ratings), Samsung guide gets OG + breadcrumb, 404 is `noindex`. Next step for the owner: add `janalabd.cv` in Google Search Console (Domain property, TXT record in Cloudflare) and submit `https://janalabd.cv/sitemap.xml`.
- Customize (17 Dec): Home leaves empty rows out (Continue watching, Watch later, Favourites, Trending, any category with nothing on the user's servers). Customize now says "Empty for now · …" under such a row when it is switched on, so it doesn't look broken (`emptyReason()` in `CustomizePage.tsx`; Next has the same in `customize_screen.dart`, filled-row ids from Home via `ViewPrefs.homeFilled`).
- Upright videos (17 Dec): `JanalaVlcActivity.autoOrient()` reads a local file's width/height/rotation with `MediaMetadataRetriever` and turns the player to `SENSOR_PORTRAIT` for a tall video; rotate button (`ic_p_rotate`, `NextChrome.Host.rotate()`, default no-op) in VLC + Exo players on phones (not live, not TV). This branch also carries #103 (Bangla VLC toast) and #110 (Customize empty hint).
