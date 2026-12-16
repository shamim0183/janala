# Janala — latest (17 Dec 2026)

Full, current guide: private repo `shamim0183/janala-server` → `docs/JANALA-PROJECT-GUIDE.md` and `docs/SESSION_HANDOFF.md`.
Every feature ships in **Normal + Next + Together** (owner rule; skill `janala-feature-parity`), Samsung/LG TV included.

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
