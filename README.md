<div align="center">

<img src="assets/logo-v3.svg" width="112" alt="CorePeek logo">

# CorePeek

**Your Mac's vitals in the menu bar, for about 10 MB of memory.**

CPU, memory, swap and storage at a glance. It even shows how much disk space Claude takes.

[![Release](https://img.shields.io/github/v/release/nandahadymulya/corepeek?color=0a84ff)](https://github.com/nandahadymulya/corepeek/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/nandahadymulya/corepeek/CorePeek.zip?displayAssetName=false&color=0a84ff)](https://github.com/nandahadymulya/corepeek/releases)
[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-0a84ff?logo=apple)](https://github.com/nandahadymulya/corepeek/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-0a84ff)](LICENSE)

</div>

## Overview

CorePeek is a small native macOS app in the style of Control Center.

| Part | What you get |
|---|---|
| **Menu Bar** | CPU, memory and storage, refreshed every two seconds |
| **Panel** | The same numbers in detail, plus swap |
| **Top Apps** | The three apps that use the most CPU and memory |
| **Claude Storage** | How much disk space Claude takes, and how much of it is cache. Off by default |
| **Warning Colors** | Orange at 85%, red at 95% |

<img src="assets/memory.svg" width="100%" alt="CorePeek memory use. Panel closed: 10 MB before you open it, 10 to 12 MB after you close it. Panel open: about 26 MB, whichever settings are on.">

> As shown in Activity Monitor. Under 1% of one CPU core in the menu bar, 0.6 MB on disk.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/nandahadymulya/corepeek/main/install.sh | sh
```

Installs, updates or repairs it. Use this line, not a browser download: the app is not notarized by Apple. [Read the script](install.sh) first if you like.

**Coming soon to the App Store.**

## Why

- **Activity Monitor has no widget.** CorePeek keeps the numbers in the menu bar, so you don't have to open a window.
- **Many tools count the file cache as used memory.** That makes a healthy Mac look full. CorePeek counts like "Memory Used" in Activity Monitor: app, wired and compressed memory.
- **A monitor should not add to the load.** CorePeek looks up the top apps only while the panel is open, and measures Claude storage at most once every ten minutes, when you open it.
- **It stays out of your way.** No dependencies and no special permissions.

<div align="center">

<img src="assets/demo.gif" width="50%" alt="Opening CorePeek from the desktop puts it in the menu bar, and clicking it there opens the panel. Turning on Show Claude Storage in Settings adds it to the panel, and clicking elsewhere closes it">

<br>

[Contributing](CONTRIBUTING.md) · [Code of Conduct](CODE_OF_CONDUCT.md) · [MIT License](LICENSE)

</div>
