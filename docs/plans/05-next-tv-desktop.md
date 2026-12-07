# 5. Janala Next (Flutter): TV and desktop

## Status (7 Dec 2026)
- Android phone: beta 0.5.x on the `next-beta` release, in-app updates, Janala signing key.
- Windows: `Janala-Next-Windows.zip` built by the `windows` job in `.github/workflows/flutter.yml`
  (`tool/patch_windows.py`: name "Janala Next", `JanalaNext.exe`, NEXT icon, 1280×760). Wide
  windows get a side menu (`main.dart`), player keys Space / ← → / ↑ ↓ / Esc. Not yet tested on a
  real PC by the owner.
- Android TV: an old `Janala-Next-TV-armv7.apk` exists on the release; the TV UI is not done.

## Next steps (only after the owner OKs the phone app)
1. Desktop polish after the owner's test on the office PC: fullscreen (F / double-click; package
   `window_manager`), remember window size, mouse hover states on cards, right-click menu.
2. Desktop updates: today "a new version is out" opens the ZIP download. Better: download the ZIP
   in-app, unzip next to the app, restart via a tiny updater exe (or ship an MSIX/Inno Setup
   installer).
3. Android TV: D-pad focus on every screen (`Focus`/`FocusTraversalGroup`), 10-foot sizes,
   LEANBACK launcher (already patched in `tool/patch_android.py`), player controls for the remote.
4. README: Next section with screenshots; website card already exists (`#next`).
5. Logo animation + intro music (`ui/logo.dart`, `assets/intro.mp3`) — owner asked for these in
   the Flutter phase.
