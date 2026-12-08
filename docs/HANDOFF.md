# Janala: start here

The full, up-to-date project guide (apps, repos, architecture, build & release routine, known traps,
open items) lives in the owner's **private** repo: `shamim0183/janala-server` → `docs/JANALA-PROJECT-GUIDE.md`.

Quick map of this public repo:
- `main`: Normal Janala (React + Capacitor Android + PC hub + Samsung/LG + website). CI: `.github/workflows/build.yml`.
- `flutter`: Janala Next (Flutter, `apps/flutter`). CI: `.github/workflows/flutter.yml`.
- New APK = bump `apps/web/android/app/build.gradle` versionCode **and** `ANDROID_LEVEL` in `scripts/make-site.mjs`.
- `apps/web/android/` is committed and is the source of truth for native code. Never copy older files over it.
