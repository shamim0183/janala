<div align="center">

<img src="docs/brand/logo-wordmark.png" width="420" alt="জানালা · Janala" />

**সব BDIX মুভি, সিরিজ আর লাইভ টিভি — এক জানালায়।**

**A Netflix-style home for every BDIX FTP & Live TV server in Bangladesh.**
Movies, series, anime and live TV from *all* the servers your ISP can reach, in one app, on any screen.

ফ্রি · সোর্স দেখা যায় · বিজ্ঞাপন নেই · বাংলা, English ও हिन्दी ভয়েস সার্চ

[![Build](https://github.com/shamim0183/janala/actions/workflows/build.yml/badge.svg)](https://github.com/shamim0183/janala/actions)
[![License: view only](https://img.shields.io/badge/license-view%20only-e50914.svg)](LICENSE)
![Platforms](https://img.shields.io/badge/Android%20%7C%20Android%20TV%20%7C%20Samsung%20%7C%20LG%20%7C%20Windows%20%7C%20Web-e50914)
[![Stars](https://img.shields.io/github/stars/shamim0183/janala?style=social)](https://github.com/shamim0183/janala/stargazers)

<a href="https://janala.janala-bd.workers.dev"><img src="https://img.shields.io/badge/🌐_Website-janala.janala--bd.workers.dev-e50914?style=for-the-badge" alt="Janala website" /></a>
<a href="https://t.me/+81JRX2cBNJFhNWM1"><img src="https://img.shields.io/badge/Telegram-Join_the_group-26A5E4?style=for-the-badge&logo=telegram&logoColor=white" alt="Telegram group" /></a>

### [🌐 Website](https://janala.janala-bd.workers.dev) · [⬇️ Download](https://github.com/shamim0183/janala/releases/latest) · [📖 বাংলা গাইড](docs/INSTALL.md) · [🐞 Report a server](https://github.com/shamim0183/janala/issues/new?template=server.md)

<img src="docs/screenshots/desktop-home.png" width="860" alt="Janala on a laptop" />

</div>

---

## ✨ Why people love it

| | |
|---|---|
| 🔌 **Zero setup** | Open the app → it finds every server that works on *your* ISP automatically. |
| 🌐 **Community powered** | Someone in Khulna adds a server? Everyone whose ISP can reach it gets it too, automatically. |
| 🆕 **Latest first** | New uploads from every server merged into **Just added**, **Trending**, Bangla, Hindi, Hollywood, South, Korean, Anime… |
| 🎬 **One title, many servers** | Same movie on 4 servers = 1 card. The fastest server plays; if it fails, the next one does. |
| 🎙️ **Voice search in Bangla, English & Hindi** | Say "জেইলার", "पठान" or "avengers". Works with the TV remote's mic. Typos are fine too. |
| 📺 **Every screen** | Android phone, **Android TV / Google TV / Mi Box**, **Samsung (Tizen)**, **LG (webOS)**, Windows/Mac/Linux, and any browser through the Hub. |
| 📡 **Live TV** | Bangla, sports, news channels from LiveTV/IPTV servers, with CH+/CH− on the remote. |
| ▶️ **Plays everything** | Built-in player with HLS, plus a one-click **Open in VLC / MX Player** for HEVC/MKV/AC3 files. |
| 🔒 **Safe by design** | No accounts, no tracking. Personal sessions never leave your device. |

<p align="center">
<img src="docs/screenshots/phone-onboarding.png" width="200" />
<img src="docs/screenshots/phone-home.png" width="200" />
<img src="docs/screenshots/phone-servers.png" width="200" />
</p>
<p align="center"><img src="docs/screenshots/tv-home.png" width="860" alt="Janala on a TV" /></p>

## 🚀 Get it

| Device | How |
|---|---|
| Android phone / tablet | Download `Janala-Android.apk` from [Releases](https://github.com/shamim0183/janala/releases/latest) and install. If Play Protect says "App scan recommended", tap **Scan app**, then **Install** |
| Android TV / Google TV / Mi Box / Fire TV | Same APK. Install it with "Downloader" or a USB stick ([guide](docs/INSTALL.md#android-tv)) |
| Windows / Mac / Linux | Run `Janala-Hub`. It opens in your browser and prints a link for every TV & phone in the house |
| Samsung smart TV (2018+, Tizen 4+) | Download `Janala-Samsung.wgt`, turn on Developer Mode on the TV, install it with [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung) (PC, Android or iPhone). The first time, Apps2Samsung asks you to sign in to Samsung to make a certificate for your TV. Don't zip the files yourself: that opens to a blank screen ([guide](docs/INSTALL.md#samsung--lg-tv)) |
| LG smart TV (webOS) | Download `Janala-LG.ipk` and install it with LG Developer Mode + webOS Dev Manager ([guide](docs/INSTALL.md#samsung--lg-tv)) |

> 🆕 **জানালা Next (beta), the new native app for phones:** written in Flutter, same features, smoother on cheap phones. [Janala-Next-arm64.apk](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-arm64.apk) (most phones) · [Janala-Next-armv7.apk](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-armv7.apk) (older phones). It installs next to the current app. Details: [`flutter` branch](https://github.com/shamim0183/janala/tree/flutter/apps/flutter).

> **Why not just a website?** BDIX servers live on private addresses (`10.x`, `172.16.x`) and don't allow other websites to read them. So the app has to run *inside your network*: on your phone or TV, or on the Hub on your PC.

## 🧠 How it works

```
          ┌─────────────── Community directory (free Cloudflare Worker) ──────────────┐
          │  public server list · "works on ISP X" stats · posters/info (TMDB proxy)  │
          └───────────────▲──────────────────────────────────────────┬────────────────┘
        reach reports     │                                          │ server list
                          │                                          ▼
   ┌──────────────────────┴──── Janala app (your phone / TV / PC) ─────────────────────┐
   │  probe servers → scan newest-first → merge titles → rows → play (fastest server)      │
   └───────────────────────────────────────┬───────────────────────────────────────────────┘
                                           │ only inside your ISP
     h5ai FTP · Apache/nginx index · Emby · Jellyfin · PHP movie sites · FlixHub · LiveTV / IPTV
```

* **Connectors** for every server type found on real BDIX networks ([research notes](docs/server-research.md)): h5ai (DhakaFlix, Discovery), autoindex, Emby/Jellyfin, CinePlex-style PHP CMS, FlixHub, Softin ISP CMS, Flussonic LiveTV, M3U.
* **Paste any link** and it's detected automatically. Portals (like DhakaFlix's home page or BAS PLAY's *Partner FTP* page) add all their partner servers at once.
* **Verification:** a server becomes *verified* when two different people's apps confirm it works. Spam or dead servers are reported and removed.

## 🔐 Security & privacy

* Only **public server addresses** are shared, never passwords or session tokens (stripped on the device *and* on the server).
* The Hub only answers devices on your **local network**, only fetches BDIX-style addresses, and re-checks every redirect and DNS answer (blocks `localhost`, cloud metadata and other SSRF tricks).
* The directory has rate limits, size limits, input cleaning, salted-hash IPs (never stored raw), and a token-protected moderation API.
* Server pages are parsed as text. Nothing from a server is ever executed.

See [SECURITY.md](SECURITY.md).

## 🛠️ Develop

```bash
git clone https://github.com/shamim0183/janala && cd janala
npm install
npm test                 # 25 tests against realistic mock servers
npm run mock             # fake BDIX servers on 127.0.0.1:18080-18087
npm run build -w apps/web && BDIX_DEV=1 npm run hub   # app + hub on http://localhost:7777
```

| Folder | What |
|---|---|
| `packages/core` | Server connectors, filename parser, catalog, search (pure TypeScript, tested) |
| `apps/web` | The app (React + Tailwind + TV spatial navigation). Same code on every platform |
| `apps/web/android` | Capacitor Android project (phone + Android TV, native HTTP, VLC/MX hand-off, voice) |
| `apps/hub` | PC Hub: serves the app to every TV/phone browser and fetches BDIX listings safely |
| `apps/tv` | Samsung Tizen & LG webOS packaging |
| (private) | The Janala servers (Cloudflare directory, admin, Insights) live in a private repository; the apps talk to them at `janala-directory.janala-bd.workers.dev` |

**Add a new server type?** Write a `Connector` in `packages/core/src/connectors/`, add a mock in `scripts/mock-servers.mjs`, add a test. PRs welcome! See [CONTRIBUTING.md](CONTRIBUTING.md).

## 📜 License, name & logo

* **Code:** [view-only license](LICENSE) (from 7 December 2026). You may read the code here; copying, modifying, building, publishing or running your own version, and using the Janala name, logo or servers, need written permission. Versions published before that date stay under [AGPL-3.0](LICENSE-AGPL-OLD-VERSIONS).
* **Name & logo:** "জানালা / Janala" and the window logo are **not** part of the license ([TRADEMARKS.md](TRADEMARKS.md)). Forks must use their own name and icon.
* **Official downloads are only on [Releases](https://github.com/shamim0183/janala/releases).** An APK from anywhere else may be fake or contain malware.

## ⚖️ Disclaimer

Janala is a **neutral media browser**, like VLC or Kodi. It hosts **no** videos and ships **no** server list. It only shows servers that users add and that your own ISP already provides. Respect the rules of your ISP and the rights of content owners. Server owners can ask for a server to be removed via an issue.

## ⭐ Support

If Janala makes your evenings better, **give it a star**. It helps other people in Bangladesh find it.

<div align="center">Made with ❤️ in Bangladesh 🇧🇩</div>
