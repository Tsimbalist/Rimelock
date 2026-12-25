<h1 align="center">
  <img src="docs/assets/logo-icon.svg" width="40" height="40" align="top" alt="Rimelock icon">
  &nbsp;Rimelock
</h1>

<p align="center">
  <b>Your VPN dropped. Your apps just froze.</b><br>
  <sub>A native macOS app that freezes selected apps the instant your VPN drops, and resumes them when it's back.</sub>
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/badge/Download_for_macOS-7C3AED?style=for-the-badge&logo=apple&logoColor=white" alt="Download for macOS"></a>
  &nbsp;
  <a href="https://tsimbalist.github.io/Rimelock/"><img src="https://img.shields.io/badge/Website-4A5578?style=for-the-badge" alt="Website"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/github/v/release/Tsimbalist/Rimelock?style=flat-square&color=7C3AED&label=release" alt="Release">
  <img src="https://img.shields.io/github/stars/Tsimbalist/Rimelock?style=flat-square&color=7C3AED" alt="Stars">
  <img src="https://img.shields.io/badge/macOS-14%2B-3B4458?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/license-GPL--3.0-3B4458?style=flat-square" alt="License">
</p>

---

> [!IMPORTANT]
> A VPN can drop silently, and apps keep talking to the internet over your real IP. **Rimelock closes that gap:** the apps you choose are frozen the moment the tunnel goes down and continue exactly where they left off when it returns.

## Features

<table>
<tr>
<td width="50%" valign="top">

**Instant freeze**<br>
Protected apps are suspended the moment the connection is lost.

</td>
<td width="50%" valign="top">

**Seamless resume**<br>
Apps unfreeze automatically when the VPN is back. Nothing is lost.

</td>
</tr>
<tr>
<td valign="top">

**Per-app protection**<br>
Pick exactly which apps to protect from a searchable list.

</td>
<td valign="top">

**Manual control**<br>
Freeze, unfreeze, launch or kill any protected app.

</td>
</tr>
<tr>
<td valign="top">

**Launch guard**<br>
An app started without the VPN is frozen immediately, before it can connect.

</td>
<td valign="top">

**Freeze timeout and alerts**<br>
Close frozen apps after a delay you choose, and get warned when the connection keeps dropping.

</td>
</tr>
<tr>
<td valign="top">

**TUN and Proxy modes**<br>
Works with a VPN interface, or routes selected apps through a local proxy bridge.

</td>
<td valign="top">

**Menu bar status**<br>
Protection state, your current IP and country, and quick controls without opening the window.

</td>
</tr>
</table>

Also included: configurable notification cards, launch at login and a built-in update check.

## Installation

1. Download the latest `Rimelock.dmg` from **[Releases](../../releases/latest)** and drag **Rimelock** to **Applications**.
2. Open the **Applications** tab, press **+** next to the apps you want to protect and turn protection on.

**Requires macOS 14 Sonoma or later.**

> [!NOTE]
> Rimelock is not distributed through the App Store and is not notarized by Apple, so macOS may warn you on the first launch. If it blocks the app, open **System Settings → Privacy & Security** and click **Open Anyway**. This is needed only once.

## How it works

```
 ┌───────────────────┐      VPN drops      ┌───────────────────┐
 │  Protected apps   │                     │  Apps frozen      │
 │  running          │ ──────────────────▶ │  You're notified  │
 └───────────────────┘                     └───────────────────┘
 ┌───────────────────┐                     ┌───────────────────┐
 │  Apps resumed     │ ◀────────────────── │  Waiting for VPN  │
 └───────────────────┘    VPN restored     └───────────────────┘
```

Rimelock continuously monitors your network connection. When the VPN is no longer active, the protected apps are suspended so they can neither send nor receive data. When the connection returns, they resume automatically. If it doesn't return within the freeze timeout, the frozen apps are closed.

## Transparency

The full source code is published here so you can see exactly what the app does. Rimelock has no analytics, no telemetry and no accounts. All settings stay on your Mac.

The only network requests it makes:

- **IP lookup** (`api.country.is`, `ipwho.is`) to show your current IP and country in the menu bar
- **GitHub API** to show the repository star count and check for updates. Read-only, no sign-in, no tokens.
- **Your own proxy** in Proxy mode, as configured by you

<details>
<summary><b>Build from source</b></summary>

```bash
git clone https://github.com/Tsimbalist/Rimelock.git
cd Rimelock
open Rimelock.xcodeproj
```

Press **Run** (`Cmd + R`) in Xcode.

</details>

## FAQ

<details>
<summary><b>Does Rimelock replace my VPN?</b></summary>

No. It works alongside your VPN client and only protects the apps you choose.

</details>

<details>
<summary><b>What happens to a frozen app?</b></summary>

It is paused, not closed. When the VPN returns, it continues where it stopped. If the VPN doesn't return within the freeze timeout (30 sec to 5 min, configurable), the app is closed.

</details>

<details>
<summary><b>Why is the app not notarized?</b></summary>

Notarization requires a paid Apple Developer account. Rimelock is a free project distributed through GitHub, so macOS shows a warning on the first launch. You can verify what the app does by reading the source code or building it yourself.

</details>

---

<p align="center">
  <sub>Found a bug or have an idea? <a href="../../issues/new">Open an issue</a>. If Rimelock is useful, a ⭐ helps a lot.<br>
  Released under the <a href="LICENSE">GPL-3.0</a> license.</sub>
</p>
