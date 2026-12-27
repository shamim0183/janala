# Rules for AI assistants and new sessions (Claude, ChatGPT/Codex, Gemini/Antigravity, Cursor, …)

Janala is live: thousands of people use it. **Pushing to `main` (Normal Janala) or `flutter` (Janala Next)
ships to every user within minutes** (website, live updates, release files). So:

1. **Never commit or push to `main` or `flutter` directly.** Never force-push, never delete or rewrite branches/tags.
2. **Start every task on a new branch** from the right base:
   - Normal Janala (React / Android / PC hub / Samsung / LG / website) → base `main`
   - Janala Next (Flutter, `apps/flutter`) → base `flutter`
   - Name it `ai/<short-task>` (e.g. `ai/fix-live-fullscreen`).
3. **Open a pull request** into that base branch. CI builds and tests the PR but publishes nothing.
   The owner (shamim0183) tests and merges. Don't merge it yourself.
4. Keep the change small and only about the task. Don't reformat or rename unrelated code. Don't bump versions unless the task needs a release.
5. Test before saying done (typecheck / build / tests / screenshots). If something could not be tested, say so.
6. Never put secrets (tokens, keys) in files, commits, logs or messages.
7. Reply to the owner in **Bangla**, short and clear.

Start by reading the project guide. The full one is in the owner's private repo
`shamim0183/janala-server` → `docs/JANALA-PROJECT-GUIDE.md`. In this repo: `docs/HANDOFF.md`.

## Save tokens: Graphify code map (4 seconds, no API key)

```
pip install graphifyy      # once per machine / session
graphify update .          # at session start and after big changes (graphify-out/ is git-ignored, so it is always fresh)
graphify def NAME          # where NAME is defined (file:line)
graphify callers NAME      # every call site
graphify outline FILE      # a file's symbols + line numbers (~15x smaller than reading the file)
graphify affected NAME     # what a change could break
```
Use these before opening whole files; then read only the lines you need.

## Code the owner can read and edit

The owner reads the code through its comments and sometimes changes small things without an AI.

- Every main file starts with a short comment: what it does and where to change the usual things (one line in Bangla helps).
- Comment the **why** (the bug, the limit, the device), not what the line plainly says. Update a comment together with its code.
- Clear names, one job per file, values that may change (texts, times, lists) as named constants at the top.
- New file, moved file or new setting: update [`docs/CODE-GUIDE.md`](docs/CODE-GUIDE.md) in the same pull request.
- Don't restructure working code only to make it look tidy.

## When a task is done
1. Update `janala-server/docs/SESSION_HANDOFF.md` (live versions, open PRs, next steps; under 60 lines) and the part of
   `docs/JANALA-PROJECT-GUIDE.md` the change touches.
2. Run `graphify update .` in every repo you changed.
3. If a working rule changed, update the private `shamim0183/ai-playbook` (`skills/token-efficient-workflow`).

## Going back if something breaks (rollback)

- **Known-good snapshots** are kept as branches named `stable/<date>-normal` / `-next` / `-server`
  (first one: `stable/2026-12-08-*`, the state on 8 Dec 2026 evening). They never deploy anything.
  Make a new one before merging anything big: `git push origin <good-commit>:refs/heads/stable/<date>-normal`.
- **Undo one change (normal way):** on GitHub open the merged pull request → **Revert** → merge the revert PR.
  CI ships the old behaviour again. Web live updates, the PC hub and Samsung/LG pick it up by themselves.
- **Native Android / Janala Next:** Android won't install a lower version, so a rollback is
  "old code + a *higher* version number" (bump versionCode + ANDROID_LEVEL, or pubspec + kVersion).
- **Back to a whole snapshot:** branch `ai/rollback-<date>` from the base branch, run
  `git checkout stable/<date>-normal -- .` (or `-next` / `-server`), commit, open a PR, the owner merges.
  Never force-push `main` / `flutter`.

## Starter prompt (copy this before giving any task)

Paste this as the first message to any AI (Claude, Antigravity, ChatGPT/Codex, Cursor, …), then write the task:

```
আগে এগুলো পড়ো, তারপর কাজ শুরু করো:
1. repo-র AGENTS.md
2. janala-server/docs/JANALA-PROJECT-GUIDE.md (private repo; না পেলে আমি file দেব)

নিয়ম:
- main বা flutter-এ কখনো push করবে না। নতুন branch ai/<কাজের-নাম> খুলে কাজ করো, শেষে pull request খোলো। merge আমি করব।
- Normal Janala হলে base main, Janala Next হলে base flutter।
- শুধু এই কাজের জন্য যা দরকার তা-ই বদলাবে।
- কাজ শেষে build/test চালাও; যা পরীক্ষা করতে পারোনি সেটা বলো।
- কোনো token/secret চাইবে না, কোথাও লিখবে না।
- আমাকে বাংলায় জানাবে: কী সমস্যা ছিল, কী বদলেছ, PR link, আর আমি কীভাবে পরীক্ষা করব।

কাজ: <এখানে bug/feature লিখুন: কোন app (Normal / Next), কোন device (ফোন / TV / PC), কী হচ্ছে আর কী হওয়া উচিত, screenshot থাকলে দিন>
```
