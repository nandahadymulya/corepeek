<div align="center">

<img src="assets/logo.svg" width="112" alt="CorePeek logo">

# CorePeek

**See CPU, memory, swap and storage at a glance, right in your Mac's menu bar.**

[![Release](https://img.shields.io/github/v/release/nandahadymulya/corepeek?color=0a84ff)](https://github.com/nandahadymulya/corepeek/releases/latest)
[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-0a84ff?logo=apple)](https://github.com/nandahadymulya/corepeek/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-0a84ff)](LICENSE)

| Settings that are on | Menu bar only | Panel open | Panel closed again |
|:---|:---:|:---:|:---:|
| None | **10 MB** | 23 MB | **10 to 12 MB** |
| Show Top Apps (default) | **10 MB** | 24 MB | **10 to 12 MB** |
| Show Claude Storage | **10 MB** | 24 MB | **10 to 12 MB** |
| Both | **10 MB** | 25 MB | **10 to 12 MB** |

<sub>Memory use on an M1 MacBook Pro, as Activity Monitor counts it. Open at Login doesn't change it.<br>The panel runs as a second process that ends three seconds after you close it, so its memory is free again. It gets ready when the pointer reaches the icon.<br>In the menu bar CorePeek uses under 1% of one CPU core. The app takes 0.6 MB on disk.</sub>

<img src="assets/panel.png" align="top" width="32%" alt="The CorePeek panel with everything on: CPU, memory, top apps, swap, storage and Claude storage">
<img src="assets/panel-minimal.png" align="top" width="32%" alt="The CorePeek panel with the optional parts off: CPU, memory, swap and storage">
<img src="assets/settings.png" align="top" width="32%" alt="The CorePeek settings with switches for Open at Login, Show Top Apps and Show Claude Storage">

<sub>The pictures show sample numbers for a MacBook Pro with M6.</sub>

</div>

## Overview

CorePeek is a small native macOS app in the style of Control Center.

| Part | What you get |
|---|---|
| **Menu bar** | CPU, memory and storage, refreshed every two seconds |
| **Warning colors** | Orange at 85%, red at 95% |
| **Top apps** | The three apps that use the most CPU and memory |
| **Claude storage** | The disk space and cache of Claude and Claude Code, off until you turn it on |
| **Settings** | Open at Login, Show Top Apps and Show Claude Storage |

Install, update or repair it with one line in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/nandahadymulya/corepeek/main/install.sh | sh
```

> [!NOTE]
> The app is not notarized by Apple, so macOS blocks a copy that you download in a browser. Use the line above instead. You can [read the script](install.sh) first.

## Why

- **Activity Monitor has no widget.** CorePeek keeps the numbers in the menu bar, so you don't have to open a window.
- **Many tools count the file cache as used memory.** That makes a healthy Mac look full. CorePeek counts like "Memory Used" in Activity Monitor: app, wired and compressed memory.
- **A monitor should not add to the load.** CorePeek looks up the top apps only while the panel is open, and measures Claude storage at most once every ten minutes, when you open it.
- **It stays out of your way.** No dependencies and no special permissions.

<div align="center">
<br>

[Contributing](CONTRIBUTING.md) · [Code of Conduct](CODE_OF_CONDUCT.md) · [MIT License](LICENSE)

<sub>Claude and its logo are trademarks of Anthropic. CorePeek is not affiliated with Anthropic.</sub>

</div>
