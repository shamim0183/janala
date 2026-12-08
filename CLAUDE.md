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
