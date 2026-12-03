# Janala — Flutter (next generation)

This branch (`flutter`) holds the native rewrite. `main` keeps the current
React/Capacitor app, the Samsung/LG TV packages, the website and the directory —
they keep shipping from `main` exactly as before.

## Plan
1. **Android TV first** (most complaints): home rows, remote (D-pad) focus, title page,
   player via media_kit (libmpv: MKV/HEVC, audio + subtitle tracks).
2. **Android phone**: same code, touch layout.
3. **PC (Windows / Mac / Linux)**: same code + media_kit — a Stremio-like desktop player.
4. Optional: move scanning/catalog logic to a Rust core (flutter_rust_bridge).

Samsung (Tizen) and LG (webOS) stay web apps — old TVs can only run web apps —
and later get a separate lightweight TV UI.

## Shared with main (unchanged)
- Directory API (`directory/`, Cloudflare Worker + D1): servers, catalog, meta, reviews
- BDIX server formats (h5ai, Emby/Jellyfin, live TV) — ported from `packages/core`

## Merging back
When the Flutter app is ready, it lands in `main` as `apps/flutter` beside the
existing apps, and the download page switches the Android/PC builds over.
