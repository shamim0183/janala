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

<a href="https://janalabd.cv"><img src="https://img.shields.io/badge/🌐_Website-janalabd.cv-e50914?style=for-the-badge" alt="Janala website" /></a>
<a href="https://t.me/+81JRX2cBNJFhNWM1"><img src="https://img.shields.io/badge/Telegram-Join_the_group-26A5E4?style=for-the-badge&logo=telegram&logoColor=white" alt="Telegram group" /></a>

### [🌐 Website](https://janalabd.cv) · [⬇️ Download](https://github.com/shamim0183/janala/releases/latest) · [📖 বাংলা গাইড](docs/INSTALL.md) · [🐞 Report a server](https://github.com/shamim0183/janala/issues/new?template=server.md)

<img src="docs/screenshots/desktop-home.png" width="860" alt="Janala on a laptop" />

</div>

---

## ✨ Why people love it

| | |
|---|---|
| 🔌 **Zero setup** | Open the app and it finds the servers that work on *your* ISP by itself. |
| 🌐 **Community powered** | Someone in Khulna adds a server? Everyone whose ISP can reach it gets it too. |
| 🎬 **One title, many servers** | The same movie on 4 servers is 1 card. The fastest server plays; if it fails, the next one does. |
| 🎙️ **Search the way you talk** | Bangla, English and Hindi voice search, typos are fine. Search by actor or director too. |
| ▶️ **Plays almost everything** | MKV, HEVC, AC3, HLS. Audio and subtitle choice, your own subtitle file, chapters, playback speed, picture-in-picture, or open in VLC / MX Player. |
| ⏯️ **Goes on where you stopped** | *Continue watching* keeps a series until its last episode. Link your devices to share your place, watchlist and favourites. |
| 📡 **Live TV that sorts itself** | Shows the channels that really play on your internet, in tabs (Bangladesh, India Bangla, News, Sports, Movies…). Switches server when a stream stalls. ↑ ↓ on a TV remote changes the channel. |
| ⬇️ **Downloads** | Save a movie or a single episode and watch it without internet (Android, PC). |
| 📺 **Every screen** | Android phone, Android TV / Google TV / Fire TV, Samsung (Tizen), LG (webOS), Windows, Mac, Linux, iPhone, and any browser at home through the PC Hub. |
| 🔒 **Private by design** | No account, no ads. You can switch off the anonymous statistics and problem reports in Settings ([what is sent](https://janalabd.cv/privacy)). |

<p align="center">
<img src="docs/screenshots/phone-onboarding.png" width="200" />
<img src="docs/screenshots/phone-home.png" width="200" />
<img src="docs/screenshots/phone-servers.png" width="200" />
</p>
<p align="center"><img src="docs/screenshots/tv-home.png" width="860" alt="Janala on a TV" /></p>

## 🚀 Get it

There are two apps with nearly the same features. They can be installed side by side.

* **Janala**: the main app, for every device.
* **Janala Next** (beta): the native app written in Flutter, smoother on cheap phones.

| Device | Janala | Janala Next |
|---|---|---|
| Android phone / tablet | [Janala-Android.apk](https://github.com/shamim0183/janala/releases/download/beta/Janala-Android.apk) | [arm64](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-arm64.apk) (most phones) · [armv7](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-armv7.apk) (older phones) |
| Android TV / Google TV / Mi Box / Fire TV | the same APK ([how to install](docs/INSTALL.md#android-tv)) | [TV-armv7](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-TV-armv7.apk) |
| Windows | [Janala-Windows.exe](https://github.com/shamim0183/janala/releases/download/beta/Janala-Windows.exe) | [Janala-Next-Windows.zip](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-Windows.zip) |
| Mac / Linux | [Mac](https://github.com/shamim0183/janala/releases/download/beta/Janala-Mac.zip) · [Linux](https://github.com/shamim0183/janala/releases/download/beta/Janala-Linux.zip) | |
| Samsung TV (2018+, Tizen 4+) | [Janala-Samsung.wgt](https://github.com/shamim0183/janala/releases/download/beta/Janala-Samsung.wgt) ([guide with pictures](https://janalabd.cv/tv)) | |
| LG TV (webOS) | [Janala-LG.ipk](https://github.com/shamim0183/janala/releases/download/beta/Janala-LG.ipk) ([guide](docs/INSTALL.md#samsung-lg)) | |
| iPhone / iPad | through the PC Hub, in the browser | [Janala-Next-iOS.ipa](https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-iOS.ipa) (needs sideloading) |

* **Android:** if Play Protect says "App scan recommended", tap **Scan app**, then **Install**.
* **Windows, Mac, Linux:** the app also works as a **Hub**. It prints a link that every TV and phone at home can open.
* **Samsung:** install the `.wgt` with [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung). Don't zip the files yourself, that opens to a blank screen.
* **Updates** arrive inside the app.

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
* **Live TV checks** run on your own device: a channel is listed as working only when its stream really answers on your internet.
* **Verification:** a server becomes *verified* when two different people's apps confirm it works. Spam or dead servers are reported and removed.

## 🔐 Security & privacy

* Only **public server addresses** are shared, never passwords or session tokens (stripped on the device *and* on the server).
* The Hub only answers devices on your **local network**, only fetches BDIX-style addresses, and re-checks every redirect and DNS answer (blocks `localhost`, cloud metadata and other SSRF tricks).
* **Anonymous statistics and problem reports** never contain film names, searches, links or passwords. Both have a switch in Settings.
* The directory has rate limits, size limits, input cleaning, salted-hash IPs (never stored raw), and a token-protected moderation API.
* Server pages are parsed as text. Nothing from a server is ever executed.

See [SECURITY.md](SECURITY.md).

## 🛠️ Develop

```bash
git clone https://github.com/shamim0183/janala && cd janala
npm install
npm test                 # unit + connector tests against realistic mock servers
npm run typecheck
npm run mock             # fake BDIX servers on 127.0.0.1:18080 and up
npm run build -w apps/web && BDIX_DEV=1 npm run hub   # app + hub on http://localhost:7777
```

Reading the code for the first time? [`docs/CODE-GUIDE.md`](docs/CODE-GUIDE.md) (Bangla) says what is where and what to change.

| Folder | What |
|---|---|
| `packages/core` | Server connectors, filename parser, catalog, search (pure TypeScript, tested) |
| `apps/web` | The app (React + Tailwind + TV spatial navigation). Same code on every platform |
| `apps/web/android` | Capacitor Android project (phone + Android TV: libVLC / ExoPlayer player, downloads, voice) |
| `apps/hub` | PC Hub: serves the app to every TV/phone browser and fetches BDIX listings safely |
| `apps/tv` | Samsung Tizen & LG webOS packaging |
| `site` | The website, [janalabd.cv](https://janalabd.cv) |
| `scripts`, `qa` | Build and release scripts, mock servers, browser tests |
| [`flutter` branch](https://github.com/shamim0183/janala/tree/flutter/apps/flutter) | Janala Next (Flutter) |

**Add a new server type?** Write a `Connector` in `packages/core/src/connectors/`, add a mock in `scripts/mock-servers.mjs`, add a test. Suggestions and pull requests are welcome, see [CONTRIBUTING.md](CONTRIBUTING.md).

## 📜 License, name & logo

* **Code:** [view-only license](LICENSE) (from 7 December 2026). You may read the code here; copying, modifying, building, publishing or running your own version, and using the Janala name, logo or servers, need written permission. Versions published before that date stay under [AGPL-3.0](LICENSE-AGPL-OLD-VERSIONS).
* **Name & logo:** "জানালা / Janala" and the window logo are **not** part of the license ([TRADEMARKS.md](TRADEMARKS.md)). They may not be used for any other app or site.
* **Official downloads are only on [Releases](https://github.com/shamim0183/janala/releases).** An APK from anywhere else may be fake or contain malware.

## ⚖️ Disclaimer

Janala is a **neutral media browser**, like VLC or Kodi. It hosts **no** videos. It only opens servers that its users have added and that your own ISP already lets you reach. Respect the rules of your ISP and the rights of content owners. Server owners can ask for a server to be removed via an issue.

## ⭐ Support

If Janala makes your evenings better, **give it a star**. It helps other people in Bangladesh find it.

<div align="center">Made with ❤️ in Bangladesh 🇧🇩</div>
