<div align="center">

<img src="docs/showcase/hero.jpg?v=2383-2" alt="AVET: Android (all 5 styles), Windows and AVET Mini" width="100%">

# AVET

**A VPN client for Android and Windows that knows which network you are on.**

📱 **[AVET for Android](https://github.com/Aramikkk/AVET/releases/latest)** · 🖥 **[AVET for Windows](#avet-for-windows)** · 🪶 **[AVET Mini, the light version](#avet-mini)**

**Separate Wi-Fi & LTE** — each network has its own servers, with whitelist bypass on mobile<br>
**Set it and forget it** — when a server stops working, AVET moves to the best one itself<br>
**Smart auto-selection** — weighs speed, stability and your habits

[![Release](https://img.shields.io/github/v/release/Aramikkk/AVET?label=release&color=2ea44f&style=flat-square)](https://github.com/Aramikkk/AVET/releases/latest)
[![Android 7.0+](https://img.shields.io/badge/Android-7.0%2B-3ddc84?style=flat-square)](#installation-android)
[![Windows 10 & 11](https://img.shields.io/badge/Windows-10%20%7C%2011-0078d4?style=flat-square)](#avet-for-windows)
[![GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue?style=flat-square)](LICENSE)
[![Downloads](https://img.shields.io/github/downloads/Aramikkk/AVET/total?label=downloads&color=2f6fed&style=flat-square)](https://github.com/Aramikkk/AVET/releases)

**[Download](https://github.com/Aramikkk/AVET/releases/latest)** · **[Features](#key-features)** · **[Screenshots](#interface)** · **[Architecture](#architecture)** · **[Build](#building-from-source)** · **[Discussions](https://github.com/Aramikkk/AVET/discussions)** · **[Русский](README.md)**

</div>

---

## Key Features

| Feature | How AVET handles it |
| :--- | :--- |
| **Separate Wi-Fi & LTE Pools** | Maintains two independent server/country lists and switches automatically when your network changes. Automatically recognizes mobile whitelist-bypass servers (`LTE Only`, `white-list`, etc.) and applies per-network check intervals and switching thresholds. |
| **Set it and forget it** | Turn the VPN on and there is no need to open the app again. Auto watches the server itself: when it stops answering, it moves to the best working one within seconds. A server that answers pings but carries nothing is caught too: AVET checks it with a real download and leaves it. When the internet itself is gone, servers are not churned. Small ping spikes do not make it jump around, and subscriptions refresh on schedule. |
| **Smart Auto-Selection** | Four modes: Optimal, Fast, Stable, and Smart. Scores servers by speed, stability, and usage habits and avoids polling sleeping nodes to save battery. |
| **Per-App / Per-Site Multi-Servers** | Assigns the best dedicated server for YouTube, Telegram, Instagram, AI services, and custom apps/domains—with isolated latency history and separate Wi-Fi/LTE pools. |
| **Living or travelling abroad** | Pick your country: everything goes direct, while Russian apps, banks, marketplaces and .ru sites go through a VPN server in Russia. For countries where little opens directly (China, Iran, Turkmenistan, Myanmar) it is the other way round: everything through the VPN, local sites direct. |
| **Protocols & Subscriptions** | VLESS, VMess, Trojan, Shadowsocks, Hysteria/Hysteria2 (with port hopping), WireGuard, REALITY, XHTTP, ECH, SHA-256 cert pinning, mux, IPv6. Supports multiple subscriptions (`clash://`, `sing-box://`, `v2rayng://`, `hiddify://`, `sub://`), manual IP/CIDR rules in Sites, fast TCP pre-checks, and in-tunnel subscription refresh. |
| **Telemetry & Power Saving** | Background speed/ping/loss history, traffic treemap, calm-flow topology, ad/phishing/miner blocking, LAN proxy sharing, Superlite & Night modes, background Home Wi-Fi auto-pause, core memory cap, and `.avet` backup with optional subscriptions. |

---

## Installation (Android)

1. Download `AVET-<version>-arm64.apk` from [Releases](https://github.com/Aramikkk/AVET/releases/latest) (optionally verify it against the `.sha256` file).
2. Install the APK (**Android 7.0+**, **arm64-v8a**).
3. Import your subscription or server config. **AVET does not bundle any VPN servers.**

> **In-app updates:** AVET checks GitHub Releases once a day (or manually in *Settings → About*) and verifies the SHA-256 checksum before launching the installer.

---

## Interface

<p align="center">
  <img src="docs/showcase/atlas_1_home.jpg?v=2349" width="85%" alt="Atlas Home on Wi-Fi"><br><br>
  <img src="docs/showcase/atlas_1_home_lte.jpg?v=2349" width="85%" alt="Atlas Home on LTE">
</p>

### Sand Style (Material 3 default)

A tactile look built around two symmetrical matte sculpted blocks — defaulting to a pure neutral monochrome **Material 3** mode (with the classic warm Sand relief available as a toggle). Picking any colored accent keeps the background and cards neutral and tints only active controls. The top card shows the country, a packet-loss & quality scale with smooth synchronized ping transitions, and session stats; the bottom card places mode switches on top and centers the round power dial flanked by speed tests with vertical comparison meters.

<p align="center">
  <img src="docs/showcase/sand_home.jpg?v=2383-2" width="85%" alt="Sand + Material 3 style: dark and light themes">
</p>

### Home Screen Widgets (Android)

Four fixed-size formats (`1×1`, `2×1`, `4×1`, `4×2`) automatically styled to match all 5 app themes, manual Day/Night mode and accent color — with oversized touch targets, vector flags, and a 24-slot signal bar on the `4×2` card.

<p align="center">
  <img src="docs/showcase/widgets.jpg?v=2381" width="76%" alt="4 fixed Android home screen widgets">
</p>

<details>
<summary>Home screen animation (GIF, 4.3 MB)</summary>
<br>
<p align="center">
  <img src="docs/home_anim.gif?v=2350" width="300" alt="AVET Home Screen (Atlas style)">
</p>
</details>

### Wide screens: foldables and car displays

On an unfolded foldable the server card sits in the middle with the best servers of other countries at its sides over a full-screen map. On a car display or a phone held sideways the countries and the card are on the left, the map on the right.

<p align="center">
  <img src="docs/showcase/atlas_7_unfolded.jpg?v=2361" width="90%" alt="Unfolded foldable: dark and light themes">
</p>

### Superlite

Power saving: the home screen keeps the map, the server card and the key figures, without the other tabs and extra checks.

<p align="center">
  <img src="docs/showcase/atlas_6_superlight.jpg?v=2349" width="85%" alt="Superlite: dark and light themes">
</p>

### Abroad

Choose the country you are in at the top of *Settings → Routing*. Everything goes direct, while Russian apps, banks, marketplaces and .ru / .su / .рф sites go through a VPN server in Russia (your subscription needs a working one; whitelist-bypass servers are not used abroad). In heavily filtered countries (China, Iran, Turkmenistan, Myanmar) everything goes through the VPN and local sites go direct. One switch turns this off, the app offers to change routes when the phone's network is in another country, and you can pick or search any city for the map.

<details>
<summary>Show screenshots for routes abroad</summary>
<br>
<p align="center">
  <img src="docs/showcase/abroad_routing.jpg?v=2349" width="85%" alt="Choosing a country, routes for Armenia, choosing a city"><br><br>
  <img src="docs/showcase/abroad_home.jpg?v=2349" width="85%" alt="Home with routes for Armenia: Yerevan on the map">
</p>
</details>

### Statistics, Connections, Topology & Traffic Map
<details>
<summary>Show statistics, topology and traffic map screenshots</summary>
<br>
<p align="center">
  <img src="docs/showcase/sand_topology.jpg?v=2381" width="85%" alt="Redesigned calm-flow Topology: dark and light themes"><br><br>
  <img src="docs/showcase/atlas_2_stats.jpg?v=2383-2" width="85%" alt="Statistics"><br><br>
  <img src="docs/showcase/atlas_5_traffic.jpg?v=2349" width="85%" alt="Traffic map by app">
</p>
</details>

### Settings & All 5 Styles (Glass, Mosaic, Studio, Atlas, Sand)
5 styles, 3 depth modes, 7 backgrounds, scroll-strip accent colour picker (with soft tint in Atlas), 8 fonts, text scaling, light mode, and accent-matched launcher icon.

<details>
<summary>Show settings screenshots</summary>
<br>
<p align="center">
  <img src="docs/showcase/settings_subscriptions.jpg?v=2349" width="90%" alt="Subscriptions & Servers"><br><br>
  <img src="docs/showcase/settings_auto_routing.jpg?v=2349" width="90%" alt="Auto-select, Routing & Ping"><br><br>
  <img src="docs/showcase/settings_general.jpg?v=2349" width="90%" alt="DNS, Power Saving & General"><br><br>
  <img src="docs/showcase/settings_themes.jpg?v=2349" width="90%" alt="Themes">
</p>
</details>

<p align="center">
  <img src="docs/showcase/styles.jpg?v=2383-2" width="95%" alt="All 5 AVET styles: Glass, Mosaic, Studio, Atlas and Sand">
</p>

---

## AVET for Windows

The same AVET on a computer: **Windows 10 (1809 or newer) and Windows 11, 64-bit**. The VPN covers the whole machine: browsers, programs and games.

- **Game mode** — Steam, Epic, Battle.net, Riot, Lesta and other games and launchers go direct, with no extra ping. Add your own game from the list. Discord and Roblox stay on the VPN; “Global” sends everything through it.
- **See where traffic goes** — programs with their own icons, sites, topology and a traffic map.
- **Per-program routes** — through the VPN or direct.
- **In the tray** — closing the window leaves the VPN running; exit from the icon's menu.
- **Start with Windows** — optional (a box in the installer or a switch in the settings).
- **Mouse** — the wheel over the card changes country, the right button pins a server, the back button and Esc go back.
- **In-app updates** with checksum verification.

<p align="center">
  <img src="docs/showcase/pc_home.jpg?v=2383-2" width="92%" alt="AVET for Windows: home">
</p>
<details>
<summary>Show Windows statistics, connections, topology and traffic screenshots</summary>
<br>
<p align="center">
  <img src="docs/showcase/pc_stats.jpg?v=2368" width="46%" alt="Statistics">
  <img src="docs/showcase/pc_connections.jpg?v=2368" width="46%" alt="Connections by program">
</p>
<p align="center">
  <img src="docs/showcase/pc_topology.jpg?v=2368" width="46%" alt="Topology">
  <img src="docs/showcase/pc_traffic.jpg?v=2368" width="46%" alt="Traffic map">
</p>
</details>

**Install:** download `AVET-Setup-<version>.exe` from [Releases](https://github.com/Aramikkk/AVET/releases/latest). The installer is not code-signed yet, so Windows may show “Windows protected your PC”: choose **More info → Run anyway** (the checksum is in the `.sha256` file). Administrator rights are required to create the system-wide tunnel. The interface is in Russian.

---

## AVET Mini

A light version with just the essentials: one big button and a list of countries. Same core and auto-selection as AVET, without the map, statistics and background tests.

- Auto or a country in one tap, with Ping and Update buttons.
- Servers: the whole world, Europe only, or everything but the CIS.
- Routing: blocked sites only, everything but Russian, by lists, or everything through the VPN.
- On mobile data, whitelist servers first and ordinary ones below.
- Ten lightweight looks with zero blur or idle animations: 5 classic glass looks (Glass, Forest, Ocean, Graphite, Ruby) and all 5 main AVET themes (Material 3, Sand, Mosaic, Studio, Atlas) under Settings → General → Look.

<p align="center">
  <img src="docs/showcase/mini_home.jpg?v=1004" width="260" alt="AVET Mini on Wi-Fi">
&emsp;&emsp;&emsp;
  <img src="docs/showcase/mini_home_lte.jpg?v=1003" width="260" alt="AVET Mini on LTE: whitelist servers and ordinary ones">
</p>

<p align="center">
  <img src="docs/showcase/mini_looks.png?v=1004" width="95%" alt="AVET Mini: Material 3, Sand, Mosaic, Studio and Atlas">
</p>

**Install:** `AVET-Mini-<version>-arm64.apk` for most phones or `-v7a.apk` for old 32-bit ones (Android 7.0+). The 32-bit build has not been tried on a real device yet.

---

## Architecture

- **`app/`** — Flutter + Riverpod UI (5 styles with **Sand** default), subscription parsers, routing rules, native Android Kotlin `VpnService` / 4 widgets / Quick Settings Tile, and native Windows Win32 C++ runner & system tray.
- **`mini/`** — **AVET Mini**, the lightweight edition sharing the same core and routing engine.
- **`tools/`** — Windows Inno Setup packaging, release manifest generator, and showcase builders.
- **`core/`** — Custom `avcore.aar` & `avet-core.exe` built on `sing-box` v1.14.10 with targeted patches:
  - isolated latency history for multi-server groups (`site-*`, `ai-*`);
  - `smart/` — habit-aware `urltest` with base-network outage detection;
  - `tcpping/` — fast TCP port pre-check before full proxy handshakes;
  - `xhttp/` — XHTTP transport (including HTTP/3);
  - `pin/` & `timeout/` — SHA-256 TLS pinning and granular probe timeouts.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/PRIVACY.md](docs/PRIVACY.md) for details. In the **Sand** style, approximate geolocation is not requested (it is only used optionally for the Atlas map).

---

## Building from Source

```bash
# 1. Build the Go core (requires Go 1.25+, gomobile, Android NDK, Python 3)
cd core && ./build-android.sh
cp bin/avcore.aar ../app/android/app/libs/avcore.aar

# 2. Run tests and build release APK (requires Flutter / Dart 3.10+)
cd ../app
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm64
```

Full build and signing instructions are in [docs/BUILDING.md](docs/BUILDING.md).

---

## Where it was tested

AVET was made by its developer for himself and every build was tried on his own Samsung Galaxy Z Fold7. All the tests ran on a [Sigma](https://sigmagate.link/) subscription. This is not an ad: AVET is tied to no service and works with any provider's subscription.

---

## Changelog & Contributing

- Full version history: [CHANGELOG.md](CHANGELOG.md).
- Bug reports and feature ideas: [Issues](https://github.com/Aramikkk/AVET/issues) / [Discussions](https://github.com/Aramikkk/AVET/discussions).
- Security policy: [SECURITY.md](SECURITY.md) · Contributing guide: [CONTRIBUTING.md](CONTRIBUTING.md).

---

## License & Credits

Licensed under [GPL-3.0](LICENSE).

- [sing-box](https://github.com/SagerNet/sing-box) (SagerNet), GPL-3.0 — networking core.
- [Flutter](https://flutter.dev) & [Riverpod](https://riverpod.dev).
- Fonts: JetBrains Mono, IBM Plex Mono, Roboto Mono, Fira Code, Source Code Pro, Manrope, Golos Text, Unbounded, Noto Color Emoji (SIL OFL); Ubuntu Mono (Ubuntu Font Licence).

<sub>AVET is a general-purpose networking tool. Users are responsible for complying with applicable local laws and service terms. Created by <a href="https://github.com/Aramikkk">Aramikkk</a>.</sub>
