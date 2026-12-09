# Flutter Architecture Guide — Pragmatic Clean Architecture + Riverpod

> Reusable blueprint for **Janala Next (`apps/flutter`)** and **any future Flutter project**.  
> Designed for **multi-platform apps** (Android Phone, Android TV, Windows, Web, iOS/macOS), **fast onboarding**, **easy testing**, and **low AI token usage**.

---

## 1. Why This Architecture?

1. **Small, focused files (50–200 lines):** Instead of editing 1,500-line screens, every feature is split into tiny, single-purpose files. Both humans and AI assistants only need to open 1–2 files per change — faster work, fewer regressions, lower token cost.
2. **One codebase, every platform:** Business logic in `domain/` and `data/` is shared cleanly across Android Phone, Android TV, Windows Desktop, and Web.
3. **UI never breaks when data changes:** Swapping an API, local database, or native plugin (`mobile_scanner`, `media_kit`, etc.) only touches `data/` or a single screen.
4. **Instant unit testing without UI or network:** Repositories are interfaces, so controllers can be tested in milliseconds with a `FakeRepository` and Riverpod's `ProviderContainer`.

---

## 2. Standard Folder Structure

```text
lib/
├── main.dart                          # App entry point wrapped in ProviderScope
├── core/                              # App-wide shared utilities (theme, i18n, config, widgets, router)
│   ├── theme/
│   ├── utils/
│   └── widgets/
└── features/                          # Feature-first modules (one folder per business feature)
    └── <feature_name>/                # e.g. sync, supporter, live_tv, catalog, player, wifi_hub
        ├── domain/                    # Pure Dart: immutable entities + abstract repository interface
        │   ├── <feature>_entities.dart
        │   └── <feature>_repository.dart
        ├── data/                      # Implementations: HTTP/API, local storage, native/engine bridges
        │   └── <feature>_repository_impl.dart
        └── presentation/              # Flutter UI + Riverpod state controllers
            ├── providers/
            │   └── <feature>_providers.dart
            ├── screens/
            │   └── <feature>_screen.dart
            └── widgets/               # Reusable feature-specific widgets
```

### Live Reference Implementation in This Repo
See `apps/flutter/lib/features/sync/`:
- `domain/sync_entities.dart` — immutable `SyncViewState` & `PairOutcome`
- `domain/sync_repository.dart` — `abstract interface class SyncRepository`
- `data/sync_repository_impl.dart` — `SyncRepositoryImpl` bridging `SyncEngine`
- `presentation/providers/sync_providers.dart` — `syncRepositoryProvider`, `syncControllerProvider` (`NotifierProvider<SyncController, SyncViewState>`)
- `presentation/screens/qr_scanner_screen.dart` — upright QR scanner powered by `mobile_scanner: ^7.5.0`
- `test/sync_qr_test.dart` — `ProviderContainer` unit test using `_FakeSyncRepository`

---

## 3. Layer Rules & Dependency Direction

```text
presentation  ───▶  domain  ◀───  data
```

| Layer | Allowed Imports | Forbidden |
|---|---|---|
| **`domain/`** | Pure Dart (`@immutable` from `meta`/`foundation` is fine) | No `package:flutter/material.dart`, no HTTP clients, no SharedPreferences, no UI widgets |
| **`data/`** | `domain/`, HTTP/DB/Storage/Native plugins, legacy engines | No `BuildContext`, no `Widget`, no navigation/toasts |
| **`presentation/`** | `domain/`, `flutter_riverpod`, Flutter UI widgets | Never call HTTP/DB directly; always go through `ref.watch(...)` / `ref.read(...notifier)` |

> **Pragmatic rule (no over-engineering):** Do **not** create dozens of boilerplate 1-line `UseCase` classes unless a flow combines multiple repositories with complex business rules. For normal CRUD/actions, `Controller (Notifier)` → `Repository` is clean, readable, and sufficient.

---

## 4. Riverpod 3 Conventions (`flutter_riverpod: ^3.5.0`)

1. **Root `ProviderScope`:** Always wrap the root app widget in `main.dart`:
   ```dart
   runApp(const ProviderScope(child: MyApp()));
   ```
2. **Repository Provider:**
   ```dart
   final syncRepositoryProvider = Provider<SyncRepository>(
     (ref) => SyncRepositoryImpl(),
   );
   ```
3. **Controller / State Provider:**
   - Use `NotifierProvider<MyController, MyState>(MyController.new)` for synchronous/stream-backed state.
   - Use `AsyncNotifierProvider` when loading async remote data with loading/error states.
4. **UI Subscriptions:**
   - Use `ConsumerWidget` or `ConsumerStatefulWidget`.
   - Use `ref.watch(provider.select((s) => s.someField))` in large widgets so only the affected widget rebuilds.
   - Trigger actions with `ref.read(provider.notifier).someAction()` inside callbacks (`onPressed`, `initState` post-frame).
   - Never call `ref.watch(...)` inside button callbacks or `initState`.

---

## 5. Testing Standard

Every new feature or refactored controller must include a fast unit test using `ProviderContainer` + `overrides`:

```dart
final container = ProviderContainer(
  overrides: [
    syncRepositoryProvider.overrideWithValue(_FakeSyncRepository()),
  ],
);
addTearDown(container.dispose);

final ctrl = container.read(syncControllerProvider.notifier);
final result = await ctrl.pair('4829');
expect(result.ok, isTrue);
```

Run before every commit/PR:
```bash
flutter analyze --no-fatal-infos --no-fatal-warnings lib test
flutter test
```

---

## 6. Multi-Platform Safety Checklist (Android, Android TV, Windows, Web)

When adding any Flutter plugin or feature:
- **Android TV:** Hardware features like camera or touchscreen must stay optional in `AndroidManifest.xml` (`android:required="false"`), and camera buttons should be hidden on TV (`!AppState.tv`).
- **Windows / Desktop:** Check the plugin's `pubspec.yaml` platforms before adding. Plugins without a Windows native C++ target (like `mobile_scanner: ^7.5.0`) compile cleanly on Windows as long as the widget is only navigated to on supported platforms.
- **Web Preview:** Avoid unguarded `dart:io` imports in shared UI files; isolate platform-specific checks in `core/` or `data/`.
- **Keep `pubspec.lock` untracked** in `apps/flutter` if the repo's CI runs `flutter pub get` cleanly per platform.

---

## 7. File-Size & Token-Efficiency Rules (For AI & Team)

1. **Target < 200 lines per file.** If a screen grows past ~300 lines, extract sub-widgets into `presentation/widgets/`.
2. **One feature per PR.** Never mix architecture refactors with unrelated bug fixes or version bumps.
3. **Incremental migration:** New features always start in `lib/features/<name>/`. Legacy code in `lib/ui/` and `lib/engine/` migrates feature-by-feature without breaking working builds.

---

## 8. Janala Next Migration Roadmap

Migrate one feature per PR after testing:
- [x] `features/sync` — Cross-device QR (`mobile_scanner: ^7.5.0`) + 4-digit Pair Code
- [ ] `features/supporter` — Themes, 15s Live Preview, bKash QR & TrxID verification
- [ ] `features/live_tv` — IPTV channels & live Football/Cricket scores
- [ ] `features/catalog` — BDIX discovery, home rows, search & watchlist
- [ ] `features/player` — MediaKit/MPV playback, subtitles & resume progress
- [ ] `features/wifi_hub` — Local Wi-Fi Hub Share for iPhone/iPad & browsers
