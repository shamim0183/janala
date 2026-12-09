# Janala — Full Project Documentation & Clean Architecture + Riverpod Guide

> **Owner:** Shamim (`shamim0183`)  
> **Scope:** Complete technical & architectural documentation for the entire **Janala** ecosystem — Backend (`janala-server`), Normal Janala (`main` — Web / Android / PC Hub / Samsung Tizen / LG webOS), and Janala Next (`flutter` — Flutter Android / Android TV / Windows PC / Web) — including the **Clean Architecture + Riverpod** standard for ongoing development and future projects.

---

## 1. High-Level System Architecture

```mermaid
flowchart TB
    subgraph Clients["Client Applications (Zero-Account, Local-First)"]
        Next["Janala Next (Flutter)\nAndroid · Android TV · Windows PC · Web\nClean Architecture + Riverpod"]
        Normal["Normal Janala (React + Vite + TS)\nAndroid Capacitor · PC Hub · Tizen · webOS"]
        iPhone["iPhone / iPad (Safari PWA)\nvia Local Wi-Fi Hub Share"]
    end

    subgraph LocalISP["User's Local ISP / BDIX Network"]
        FTP["BDIX FTP & Media Servers\n(h5ai, Apache, CMS, FlixHub, Softin)"]
        IPTV["ISP Live TV IPTV Servers\n(e.g. 172.20.5.50, 10.x, 103.x)"]
    end

    subgraph Cloud["Cloudflare Edge Backend (janala-server)"]
        Dir["Directory Worker\n(directory.janala.net)\n/v1/servers · /v1/sync · /v1/supporters\n/v1/football · /v1/cricket"]
        D1[("Cloudflare D1 (SQLite)\nservers · sync_rooms · sync_pins\nsupporters · supporter_requests")]
        Admin["Insights & Admin Dashboard\n(admin.html · index.html)\nAnalytics · Announcements · bKash Approval"]
    end

    Next -->|Direct LAN/BDIX Stream| FTP
    Next -->|HTTP 200 Probe + HLS| IPTV
    Normal -->|Direct LAN/BDIX Stream| FTP
    Normal -->|HTTP 200 Probe + HLS| IPTV
    Next -->|Wi-Fi Hub Range 206 Proxy| iPhone

    Next <-->|Sync, Directory, Scores, Support| Dir
    Normal <-->|Sync, Directory, Scores, Support| Dir
    Dir <--> D1
    Admin <-->|ADMIN_TOKEN| Dir
```

### Repositories & Branches
| Component | Repo & Branch | Tech Stack | Targets |
|---|---|---|---|
| **Backend & Admin** | `shamim0183/janala-server` (`main`) | Cloudflare Workers (TypeScript), D1 SQLite, Wrangler | Edge API + Admin & Insights web panels |
| **Normal Janala** | `shamim0183/janala` (`main` / PR #18 `ai/web-qr-sync-supporter`) | React 18, TypeScript, Vite, Tailwind, Capacitor, Node PC Hub | Android, Windows PC Hub, Browser, Samsung Tizen, LG webOS |
| **Janala Next** | `shamim0183/janala` (`flutter` / PR #17 `ai/next-qr-sync-supporter`) | Flutter 3, Dart, **Riverpod**, **Clean Architecture**, `media_kit`, `mobile_scanner` | Android Phone/Tablet, Android TV (D-pad), Windows PC, Web |

---

## 2. Clean Architecture + Riverpod Standard (Flutter & Future Projects)

Every new feature in **Janala Next** (and any future Flutter project) follows **Feature-First Clean Architecture + Riverpod** so business logic is decoupled from UI, 100% unit-testable without a device, and cheap to maintain across Android, TV, Windows, and Web from a single `lib/` codebase.

### 2.1 Layer Architecture & Dependency Rule

```mermaid
flowchart LR
    P["Presentation Layer\n(Screens · Widgets · Riverpod Notifiers/Providers)"]
    D["Domain Layer (Pure Dart)\n(Entities · Repositories Interfaces · Use Cases · Rules)"]
    A["Data Layer\n(API Clients · Local Storage · Probers · Repo Impls)"]

    P -->|depends on| D
    A -->|implements| D
    P -.->|wired via Riverpod Providers| A
```

**Golden Rules:**
1. **`domain/` is 100% pure Dart** — ZERO imports of `package:flutter/*`, `package:http/*`, or `shared_preferences`. Contains immutable entities, abstract repository interfaces, and pure deterministic rules (e.g., `pickMatchCandidates`, `assignExclusiveChannels`, `canonicalChannelKey`).
2. **`data/` implements `domain/` contracts** — Handles HTTP calls, Cloudflare Worker sync, local cache, ISP HTTP 200 probing, and hardware plugins.
3. **`presentation/` holds UI + Riverpod State** — Widgets watch `Provider` / `NotifierProvider` / `StateNotifierProvider` via `ConsumerWidget` / `ConsumerStatefulWidget`. Widgets NEVER call raw `http.get` or contain complex business rules.
4. **One Single Codebase (`lib/`)** — All platforms (Android Phone, Android TV, Windows PC, Web) share the exact same domain, data, and responsive presentation widgets.

### 2.2 Folder Structure Blueprint (Copy for Any Feature or New Project)
```text
lib/
├── core/                         # Shared primitives, constants, types, i18n, theme
│   ├── catalog.dart
│   ├── chan_match.dart
│   ├── parse.dart
│   └── types.dart
├── features/                     # Feature-first Clean Architecture modules
│   ├── sync/                     # ✅ Implemented in Clean Architecture + Riverpod
│   │   ├── domain/
│   │   │   ├── sync_entities.dart
│   │   │   └── sync_repository.dart
│   │   ├── data/
│   │   │   └── sync_repository_impl.dart
│   │   └── presentation/
│   │       ├── providers/sync_providers.dart   # Riverpod Notifier & Providers
│   │       └── screens/qr_scanner_screen.dart  # mobile_scanner ^7.5.0
│   ├── live_tv/                  # ✅ Implemented in Clean Architecture
│   │   ├── domain/
│   │   │   └── isp_channel_probe.dart          # Strict broadcaster map + exclusive slot solver
│   │   ├── data/
│   │   │   └── isp_channel_prober.dart         # Cached parallel HTTP 200 ISP prober
│   │   └── presentation/
│   │       └── score_only_dialog.dart          # Bilingual EN/BN Score-Only popup
│   ├── supporter/                # Target migration module (bKash + Themes + Popups)
│   └── catalog/                  # Target migration module (BDIX FTP scanner + Search)
└── ui/                           # App shell & screens (gradually migrating into features/)
```

### 2.3 Riverpod State Pattern
- Root app is wrapped in `ProviderScope` in `lib/main.dart`.
- Each feature exposes typed providers in `presentation/providers/<feature>_providers.dart`:
  - **Repository Provider:** `final syncRepositoryProvider = Provider<SyncRepository>((ref) => SyncRepositoryImpl());`
  - **Controller / Notifier:** `final syncControllerProvider = NotifierProvider<SyncController, SyncState>(SyncController.new);`
  - **Testing:** Override `syncRepositoryProvider` in `ProviderContainer(overrides: [...])` to test full state transitions in milliseconds without network or disk I/O.

---

## 3. Core Features & Technical Design

### 3.1 BDIX FTP & Media Catalog Engine
- **Auto-Discovery & Soft Delta Sync:** Fetches curated BDIX server list from `directory.janala.net/v1/servers` every **6 hours** (soft delta sync adds newly verified servers without wiping user servers).
- **Strict HTTP 200 Manual Server Add:** When a user manually adds a server IP/URL, both apps verify an actual **HTTP 200** response before saving locally or submitting to `/v1/servers`. Failed/dead IPs are rejected and never saved.
- **1-Minute Scan Indicator Auto-Hide:** Both Normal Janala (`SCAN` spinner in `Nav.tsx`) and Janala Next (`StatusStrip` in `widgets.dart`) automatically hide the background scanning banner after **60 seconds** so it never annoys users during slow BDIX crawls.
- **Cross-App Title Keys:** Both apps generate identical keys (`t:<normalized-title>:<year>`) so Continue Watching, Favourites, and Watchlist sync seamlessly between Normal Janala and Janala Next.

### 3.2 Live TV & Exclusive ISP Match Prober
- **Clean Category Normalization (`cleanLiveCategory`):** Collapses messy M3U `group-title` metadata (`News;Sports`, `SPORTS CHANNELS`, `Undefined`) into clean categories (`Sports`, `Bangla`, `News`, `Movies`, `Kids`, `Hindi / India`, `English`, `Music`, `Documentary`, `Islamic`, `Entertainment`, `Other`).
- **Strict Verified South Asia Broadcaster Rules (`keywordsForMatch`):**
  - Maps tournaments strictly to verified South Asia/BD broadcasters (e.g. `Bangladesh / BPL / Asia Cup` → `T Sports / GTV`; `ILT20` → `Zee Cinema / Zee TV`; `ISPL` → `T Sports / Sony Ten 2`; `India / IPL / ICC` → `Star Sports 1/2`; `ENG/SA/SL/WI` → `Sony Sports Ten 5/1/2`).
  - **Zero loose fallback:** Domestic/unbroadcast tournaments (`Logan Cup`, `CSA 4-Day`, `Ranji`, etc.) and unknown leagues return `[]` → honestly shown as **Score Only** instead of opening random wrestling/unrelated channels.
- **Parallel HTTP 200 ISP Probing (`IspChannelProber`):** Checks local ISP IPv4 channels (`10.x`, `172.16-31.x`, `192.168.x`, `103.x`) first with a 5-minute TTL cache and displays `▶ Channel Name · Active IP`.
- **One-Channel-Per-Live-Slot Conflict Resolution (`assignExclusiveChannels`):** Canonicalizes channel names (`T-SPORTS-HD` / `T Sports SD` → `t sports`) across all simultaneous live matches so **one physical TV channel can never be assigned to two live matches at once**.
- **Bilingual Score-Only Popup (EN + বাংলা):** Tapping a Score-Only match opens a modal displaying the live scoreboard + clear localized explanation (`Live Score Only` / `শুধুমাত্র লাইভ স্কোর`) that the broadcast channel isn't active on the user's ISP Live TV IP.

### 3.3 Cross-Device Sync (QR + 4-Digit PIN)
- **Zero Login / Privacy-First:** Uses a random room key synced via `/v1/sync`. No email, password, or phone number required.
- **Pairing Methods (Identical Across All Platforms):**
  1. **QR Code Scan:** Uses `mobile_scanner: ^7.5.0` (in-app live camera viewfinder in Janala Next) and web QR scanner in Normal Janala.
  2. **4-Digit PIN:** One device generates a 10-minute 4-digit PIN via `POST /v1/sync/pin`; the other device enters the 4 digits to link instantly.
- **Fully Automatic Sync Lifecycle:** Auto-syncs on app open, app resume, `My List` open, 2s debounced after any change, 60s background poll, AND on app close/pause (`AppLifecycleState.paused`/`detached`, `pagehide`).
- **Watchlist Fallback Cards:** If a synced Watchlist item hasn't been scanned on the local device yet, `My List` still renders it cleanly as `"Synced from your other device"`.

### 3.4 Voluntary bKash Supporter System & Live Theme Previews
- **bKash-Only Branded UI (Admin-Driven, Zero Hardcoded Numbers):**
  - Admin configures `bKash (Personal)` number and optional `bKash QR` image in `admin.html`.
  - Both apps render a branded `#E2136E` bKash pink card with custom vector bKash logo, `Send Money · Personal` badge, single-line formatted number (`01838-326265`), 1-tap `Copy → Copied ✓`, and bilingual server-maintenance copy explaining users can support with any amount.
- **Home Corner Pulsing `❤️ Support` Pill:** Shown in the top-right corner of Home (mobile + desktop); auto-hides once the user is an active Supporter.
- **Polite Support Popup Cadence:** Silent for the first 3 days of a new install, then at most once every 7 days; auto-hidden for 30 days (or Lifetime) across all linked devices upon approval.
- **In-App TrxID Submission + 1-Click Admin Approval:** User submits bKash TrxID (or last 4 digits) → Admin approves (`30 days` or `Lifetime`) in 1 click → Supporter badge + all **5 premium themes** unlock automatically on all linked devices.
- **15-Second Live Theme Preview:** Users can tap `👁 Try 15s` on any locked theme to experience the full app in that theme live for 15 seconds before auto-reverting.

### 3.5 Wi-Fi Hub Share (iPhone / Safari LAN Streaming)
- Runs a lightweight local HTTP server inside the desktop/Android app that serves a Safari-friendly PWA, proxies local BDIX video streams with full **HTTP Range 206** seeking, rewrites HLS `.m3u8` playlists, and blocks unregistered tokens.

---

## 4. Backend API & Database (`janala-server`)

### Key Endpoints (`directory/src/index.ts`)
| Endpoint | Method | Purpose |
|---|---|---|
| `/v1/servers` | `GET` / `POST` | Curated BDIX & Live TV directory + verified HTTP 200 user submissions |
| `/v1/sync` | `GET` / `PUT` | Pull/push room state (Continue Watching, Favourites, Watchlist, Theme) |
| `/v1/sync/pin` | `POST` / `GET` | Create & redeem 10-minute 4-digit pairing PINs |
| `/v1/supporters` | `GET` | Public supporter config (`bkash`, `hasQr`, supporter wall) + room supporter status |
| `/v1/supporters/request` | `POST` | Submit bKash TrxID / last-4 verification request linked to room key |
| `/v1/admin/supporters/*` | `GET` / `POST` | Admin-only (`ADMIN_TOKEN`) bKash config update + 1-click Approve (30d / Lifetime) |
| `/v1/football`, `/v1/cricket` | `GET` | Cached ESPN live scores & schedules (2 min TTL when live) |

### Cloudflare Insights Permanent Token Setup
To view Cloudflare Worker requests & D1 row metrics in `insights/public/index.html` without expiration:
1. Create a Custom API Token in Cloudflare (`dash.cloudflare.com/profile/api-tokens`) with **`Account → Account Analytics → Read`** and **`Account → Account Settings → Read`**, leaving **TTL / End Date empty**.
2. Open Insights → **Settings** → paste Token + Account ID → **Save**.
*(Never delete `GitHub deploy (janala)` or `janala-deploy` tokens — they power GitHub Actions CI/CD.)*

---

## 5. Build, Test & CI/CD Commands

### Normal Janala (`shamim0183/janala`, branch `main` / PR #18)
```bash
npm run typecheck      # TypeScript check across packages/core + apps/web
npm test               # Vitest unit & 30k-title performance tests (31/31)
npm run build          # Production web bundle
```

### Janala Next (`shamim0183/janala`, branch `flutter` / PR #17)
```bash
cd apps/flutter
flutter analyze --no-fatal-infos lib test
flutter test           # Core, TV remote, channel match, QR/Riverpod sync, Live match prober, Wi-Fi Hub (35/35)
flutter build apk --release
flutter build windows --release
```

### Backend (`shamim0183/janala-server`, branch `main`)
```bash
cd directory && npx wrangler deploy
cd insights && npx wrangler deploy
```

### Branch & Release Policy
- **Backend (`janala-server`):** Changes go via PR to `main` → GitHub Actions deploys automatically to Cloudflare Workers.
- **Client Apps (`janala`):** Feature work goes on PR branches (`ai/web-qr-sync-supporter` for Normal Janala, `ai/next-qr-sync-supporter` for Janala Next). GitHub Actions builds test artifacts (Android APK, Windows EXE/Hub) on every push. Never merge to `main` or `flutter` until owner confirms device testing passes.

---

## 6. AI Agent & Future Project Playbook

To keep token usage low and code quality consistent across future sessions or new apps:
1. **Always start by reading `AGENTS.md`, `docs/FULL_PROJECT_DOCUMENTATION.md`, and `docs/FLUTTER_ARCHITECTURE.md`.**
2. **Enforce Clean Architecture + Riverpod** for every new feature (`domain/` pure Dart → `data/` impls → `presentation/` Riverpod + UI).
3. **Keep Normal Janala and Janala Next at feature parity** — identical UX flows, bilingual EN/BN strings, and data formats.
4. **Always write unit tests for domain rules** (parsing, sync keys, broadcaster matching, exclusive channel assignment) before pushing.
