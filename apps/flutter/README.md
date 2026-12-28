# Janala Next (Flutter)

The native Janala app. It finds the BDIX movie servers your internet can open, scans them, and plays MKV, HEVC and almost any sound,
without a web view, so it stays smooth on cheap phones. It installs next to the main Janala app.

## Download

| Device | File |
|---|---|
| 📱 Android phone (most) | [Janala-Next-arm64.apk](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-arm64.apk) |
| 📱 Android phone (older) | [Janala-Next-armv7.apk](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-armv7.apk) |
| 📺 Android TV | [Janala-Next-TV-armv7.apk](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-TV-armv7.apk) |
| 💻 Windows | [Janala-Next-Windows.zip](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-Windows.zip) |
| 🍎 iPhone / iPad | [Janala-Next-iOS.ipa](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-iOS.ipa) (needs sideloading) |

Samsung (Tizen) and LG (webOS) TVs can only run web apps, so they use the main app from the `main` branch.

## Where things are

| Folder | What |
|---|---|
| `lib/core/` | Dart port of `packages/core`: file-name parser, catalog, Bangla / Hindi search, server connectors. Same test cases as the original |
| `lib/engine/` | Servers, scanning, channel check, sync, backup, statistics, problem reports, Windows update |
| `lib/features/<name>/` | One folder per feature with `domain`, `data`, `presentation`: `catalog`, `live_tv`, `playback`, `downloads`, `local`, `sync`, `wifi_hub`, `settings`, `supporter` |
| `lib/ui/` | App shell, shared widgets, "What's new" |
| `test/` | Unit, widget and player tests. `live_player_test.dart` plays fake channels that hang, drop, stay silent or are dead |
| `tool/` | Patches for the generated Android, Windows and iOS projects, the built-in server list |

The Android, Windows and iOS project folders are not committed. CI makes them with `flutter create` and then runs the `tool/` patches,
so a native change belongs in `tool/`.

## Good to know

- **Each internet is remembered.** Servers are checked once per ISP and the result stays on the device. The next start on the same
  network needs no new check.
- **Titles are saved on the device**, so the next start shows everything at once.
- **The player** is mpv through media_kit. MX Player or VLC can be chosen in Settings.
- **Every feature also goes into the main app** (`main` branch), with the same text and the same rules.

## Build and test

```sh
cd apps/flutter
flutter create --org net.janala --project-name janala_next --platforms android .
python3 tool/patch_android.py
flutter analyze && flutter test
flutter build apk --release --split-per-abi
```

A new version raises `version` in `pubspec.yaml` and `kVersion` in `lib/ui/whats_new.dart`. A push to `flutter` publishes to the
`next-beta` release within minutes, so work on an `ai/<task>` branch and open a pull request. Rules: [AGENTS.md](../../AGENTS.md).
