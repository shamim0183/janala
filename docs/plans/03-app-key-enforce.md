# 3. App key: from "count" to "enforce"

## What exists (shipped 7 Dec 2026)
- Official builds carry an **app key**. CI computes it as
  `sha256("janala-app-key:" + CLOUDFLARE_API_TOKEN)` (first 40 hex chars) in an "App key" step
  (`.github/workflows/build.yml`, `flutter.yml`, `catalog.yml`); copies built from GitHub don't
  have the Cloudflare secret, so they have no key.
- Web app: `VITE_APP_KEY` → `?k=` on every directory call (`apps/web/src/lib/directory.ts`).
  PC hub: `apps/hub/src/appkey.ts` written by `scripts/app-key.mjs`. Flutter:
  `--dart-define=APP_KEY` → `dirUri()` in `lib/engine/engine.dart`. CI scripts send
  `X-Janala-Key`.
- Directory worker (`directory/src/index.ts`): `official(req, env)` checks `?k=` or
  `X-Janala-Key` against the `APP_KEYS` secret (set by `deploy-directory.yml`).
  `APP_ONLY` = whoami, servers, reach, report, meta, trending, export, pair, catalog, channels,
  hello. Open to everyone: `/`, `/stremio/*`, reviews, `/pair/<code>` pages, tv posters,
  `/v1/dl`, admin.
- `KEY_MODE` in `directory/wrangler.toml`: `count` (now) answers everyone and tallies devices
  without a key in `unofficial_daily`; Insights shows **Copies (no app key)**.

## When to switch to enforce
Old official apps (installed before 7 Dec 2026) have no key either. Switch when the
"Copies (no app key)" number in Insights stays small for a week compared with "Devices today",
i.e. most people updated. Android/PC/browser update themselves; Samsung/LG need plan 2 or a
re-install; Janala Next updates in-app.

## How to switch
1. `directory/wrangler.toml`: `KEY_MODE = "enforce"`, push to `main` (Deploy directory runs).
2. Check: Insights still shows devices today; `curl https://janala-directory.janala-bd.workers.dev/v1/servers`
   → 403; with the app's `?k=` → 200.
3. If something official broke, set it back to `count` and push (takes ~1 minute).

## Rotating the key
Changing the Cloudflare token changes the key. To rotate without breaking installed apps, put
both keys in `APP_KEYS` (comma separated) for a few weeks: compute the old one by hand and add a
`wrangler secret put APP_KEYS` with `old,new`.

## Limits (be honest with the owner)
The key is inside every official app, so a determined person can extract it. This stops casual
copies, not experts. If abuse appears: rotate the key, rate-limit per IP (already
`limitedMem`), or add per-device signed tokens.
