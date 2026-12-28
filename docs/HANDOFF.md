# Janala: start here

For anyone (person or AI) who is about to change this repository. Read [`AGENTS.md`](../AGENTS.md) first: it has the working rules.
Current versions are on the [Releases](https://github.com/shamim0183/janala/releases) page and in `NEWS_ID` / `kVersion`, not in this file,
so it never goes stale.

## Two branches, two apps

| Branch | App | Code | CI |
|---|---|---|---|
| `main` | Normal Janala: Android, Android TV, PC hub, Samsung, LG, web, website | `apps/`, `packages/core`, `site/` | `.github/workflows/build.yml` |
| `flutter` | Janala Next: Android, Android TV, Windows, iOS | `apps/flutter` | `.github/workflows/flutter.yml` |

A feature or fix goes into **both** apps, with the same text and the same rules. Matching files keep matching names
(`liveCats.ts` ↔ `live_cats.dart`, `backup.ts` ↔ `backup.dart`), and matching test cases.

## Releases

- A push to `main` or `flutter` ships to every user within minutes. Work on `ai/<task>`, open a pull request, the owner merges.
- `main` releases wait for each other. Merge one pull request, let its run finish, then the next.
- New Android app version: raise `versionCode` in `apps/web/android/app/build.gradle` **and** `ANDROID_LEVEL` in `scripts/make-site.mjs`.
  Changes only in the web part need neither, they arrive as a live update.
- Every release adds a line to "What's new" (`apps/web/src/components/WhatsNew.tsx`, `NEWS_ID`; Next: `whats_new.dart`, `kVersion`).
- `apps/web/android/` is committed and is the source of truth for native code. Never copy older files over it.
- Undo: revert the pull request. Before a bigger merge, keep a `stable/<date>-…` branch.

## Rules that cost us a bug each

- **Pages loaded on demand** go through `pageFile()` (`apps/web/src/lib/pageFile.ts`), or an open window breaks after an update.
- **libVLC:** never stop, release or change the media of a playing player on the main thread, it can wait for a hanging stream and
  freeze the app. Use `freshPlayer()` / `letGo()` in `JanalaVlcActivity`.
- **Requests to unknown servers** need a total time limit and a size limit (`deadlineMs`, `maxBytes`). Some never stop answering.
- **"No answer" may be our own line.** A channel or server is marked dead only while others still answer.
- **Android closes an app** whose saved state passes 1 MB: take big data out of the plugin call before opening another screen.
- **TV remote:** no bare `<button>` or `<input>`, use `F` / `FocusWrap`; popups use `<Zone trap className="jl-modal …">` and `guardBack()`.
  Old Samsung sets run Chromium 56 to 63: no flex `gap`, no RegExp lookbehind.
- **Statistics or reports:** anything new that is sent needs the privacy page and "What's new" changed in the same release.

## Website (janalabd.cv)

- `site/wrangler.toml` serves `janalabd.cv` and `www.janalabd.cv`. The page is `site/static/index.html`; `englishPage()` in
  `scripts/make-site.mjs` makes `/en` from it. Canonical addresses have no `.html`.
- `janala.janala-bd.workers.dev` must stay live: installed apps read their updates from it.
- The FAQ in the JSON-LD must match the visible FAQ word for word. Describe Janala as a player that finds servers on the user's own ISP,
  never as a place to download films.

## Test

```bash
npm ci && npm test && npm run typecheck && npm run build -w apps/web
```

Browser tests: [`qa/README.md`](../qa/README.md). Live TV player changes must also pass the `live-player` job in CI and
`test/live_player_test.dart` in Janala Next. Say plainly what was not tested on a real device.
