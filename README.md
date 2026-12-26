<img src="assets/logo.svg" width="112" alt="CorePeek logo">

# CorePeek

## Overview

A small native macOS menu bar monitor for CPU, memory, swap and storage, in the style of Control Center. The icons turn orange at 85% and red at 95%, and the numbers refresh every two seconds. Click them to see details and the three apps that use the most CPU and memory.

<img src="assets/panel.png" width="406" alt="The CorePeek panel with CPU, memory, top apps, swap and storage">

Turn on "Open at login" or hide the top apps in Settings, at the bottom of the panel.

Needs macOS 26 or later. To install, update or repair it, paste this in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/nandahadymulya/corepeek/main/install.sh | sh
```

You can [read the script](install.sh) first. The app is not notarized by Apple, so macOS blocks a copy that you download in a browser.

## Why

- **Activity Monitor has no widget.** CorePeek keeps the numbers in the menu bar, so you don't have to open a window.
- **Many tools count the file cache as used memory.** That makes a healthy Mac look full. CorePeek counts app, wired and compressed memory, like "Memory Used" in Activity Monitor.
- **A monitor should not add to the load.** CorePeek uses 10 to 25 MB of memory and almost no CPU. It looks up the top apps only while the panel is open. It has no dependencies and needs no special permissions.
