# Janala — planned features (notes for whoever builds them next)

Each file here is a self-contained plan: what the owner wants, how it fits the current code,
and the steps to build and test it. Written for an AI coding assistant (Antigravity, Claude…)
or a developer picking the work up cold.

| # | Plan | Status |
|---|------|--------|
| 1 | [Announcements / popup posts from the admin page](01-announcements.md) (incl. Eid salami) | not started |
| 2 | [Samsung / LG TV self-update](02-tv-self-update.md) | not started |
| 3 | [App key: switch from "count" to "enforce"](03-app-key-enforce.md) | key shipped 7 Dec 2026, mode = count |
| 4 | [Premium / subscription](04-subscription.md) | idea — needs legal advice first |
| 5 | [Janala Next: TV + desktop polish](05-next-tv-desktop.md) | Windows beta shipped |

## Ground rules that apply to every plan

- **Repos / branches:** `main` = current app (React + Capacitor, Samsung/LG, PC hub, website,
  Cloudflare workers). `flutter` = Janala Next (`apps/flutter`). CI builds both on push.
- **Secrets never go in code.** Cloudflare: `ADMIN_TOKEN`, `SALT`, `TMDB_KEY`, `APP_KEYS`.
  GitHub: `CLOUDFLARE_API_TOKEN`, `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`.
- **Cloudflare free limits:** D1 5M rows read / 100k written per day (resets 00:00 UTC = 6 AM
  Bangladesh); Worker requests 100k/day; static assets free. Anything every device does must
  ride along with the existing once-a-day `POST /v1/hello`, or be a static file.
- **Old Samsung TVs (Tizen 4 ≈ Chrome 56):** no CSS `inset`, no flex `gap` — use margins / top-left.
- **TV remote:** every new screen needs norigin spatial-navigation focus (see `apps/web/src/components/ui.tsx`:
  `F`, `Zone trap`, `setFocus`). Test with arrow keys + Enter + Back.
- **Language:** English by default; every string in both English and Bangla (`t()` in web,
  `t(en, bn)` in Flutter).
- **Test before pushing:** `npm test`, `npm run typecheck`, a Playwright run on phone + TV sizes
  (see `docs/QA.md`), and for Flutter `flutter analyze && flutter test` (CI runs them).
- **License:** view only from 7 Dec 2026 (see `LICENSE`).
