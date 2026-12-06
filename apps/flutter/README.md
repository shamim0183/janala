# জানালা Next — the native Janala (Flutter)

The next-generation Janala app, written in Flutter. It does everything the current app does —
finds the BDIX movie servers your internet can open, scans them, and plays MKV / HEVC / any sound —
but as a real native app: smooth on cheap phones, no web view.

**Download (beta):** [Janala-Next-arm64.apk](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-arm64.apk)
(most phones) · [Janala-Next-armv7.apk](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-armv7.apk)
(older phones) — installs next to the current Janala app.

## Status

| Platform | State |
|---|---|
| 📱 Android phone | **beta — ready to test** |
| 📺 Android TV | next (after the phone app is approved) |
| 💻 Windows / Mac / Linux | after that |

Samsung (Tizen) and LG (webOS) TVs keep the web app on `main`: those TVs can only run web apps.

## What's inside

- **Same brain as the current app.** `lib/core/` is a line-by-line Dart port of `packages/core`
  (file-name parser, catalog, Bangla/Hindi-aware search, h5ai / Index-of / Emby / Jellyfin /
  live TV), checked by the same test cases (`test/core_test.dart`, run on every push).
- **Each internet remembered** (`lib/engine/engine.dart`). The first time on an ISP every server is
  checked once and the result is saved on the phone. Opening the app again on the same network
  needs no checks and no Cloudflare request; going to the office or a friend's house is checked
  once and remembered too. New servers added by anyone arrive with the server list (a free static
  file, fetched at most twice a day).
- **Titles saved on the phone.** Working servers are scanned two at a time, newest folders
  first, and kept on the phone, so the next start shows everything instantly.
- **Screens.** Animated window-logo splash with the intro tune · Home (featured title, Continue
  watching, Watch later, Favourites, Trending, New, every category) · Movies and Series with
  category and year chips · Live TV by category · Search (Bangla, Hindi or English, typos, a year
  alone) · title page (every copy with quality and size, seasons and episodes, resume) · Settings
  (language, player, servers on this internet, Telegram help).
- **Player.** mpv through media_kit: MKV, HEVC, AC3/DTS, audio and subtitle tracks inside the
  file, `.srt` files next to it, double-tap ±10 s, fit/fill, next episode, resume. MX Player or
  VLC can be chosen instead in Settings.
- **Type.** Inter + Hind Siliguri are bundled, so Bangla looks right on every phone.

## Build

CI (`.github/workflows/flutter.yml`) builds the APKs on every push to the `flutter` branch and
publishes them to the `next-beta` release. Locally:

```sh
cd apps/flutter
flutter create --org net.janala --project-name janala_next --platforms android .
python3 tool/patch_android.py      # launcher icon, TV banner, plain-http BDIX servers
flutter test
flutter build apk --release --split-per-abi
```

## Merging back

When the phone, TV and PC builds are approved, this lands in `main` as `apps/flutter` beside the
existing apps, and the download page switches the Android / PC builds over.
