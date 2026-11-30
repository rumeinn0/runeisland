# RuneIsland

[![Continuous Release](https://github.com/rumeinn0/runeisland/actions/workflows/release.yml/badge.svg)](https://github.com/rumeinn0/runeisland/actions/workflows/release.yml)
[![Latest Release](https://img.shields.io/github/v/release/rumeinn0/runeisland)](https://github.com/rumeinn0/runeisland/releases/latest)
![Platform](https://img.shields.io/badge/macOS-14.0%2B-black)

A native macOS Dynamic Island & Notch utility built with Swift, SwiftUI, and AppKit.

> **Note:** The application UI and system permission prompts are currently in Turkish.

## Download

Download the latest `.dmg` installer (with `SHA256SUMS.txt`) from [GitHub Releases](https://github.com/rumeinn0/runeisland/releases/latest). Every commit pushed to `main` automatically builds and publishes a new release.

## Features

- **Dynamic Island & Notch Styles:** Adapts to MacBooks with a notch or renders as a floating Dynamic Island on flat displays.
- **Media & Live Audio Visualizer:** Controls **Spotify** and **Apple Music**, displays album art with adaptive accent themes, and includes a real-time audio spectrum equalizer.
- **Synchronized Lyrics & Karaoke:** Dedicated lyrics window with synchronized scrolling and shareable lyric cards.
- **Custom Side HUD:** Replaces the default macOS volume and brightness HUDs with a minimal edge bar (left, right, top, or bottom).
- **Expanded Panel Tabs:**
  - **Music** — Playback controls, progress scrubbing, and audio output info
  - **Lyrics** — Live synced lyrics view
  - **Today** — Weather and upcoming calendar events
  - **Shortcuts** — Quick system actions
  - **Stopwatch & Timer** — Built-in stopwatch and countdown timer
  - **File Shelf** — Temporary drag-and-drop file shelf
  - **Clipboard History** — Recent clipboard items
  - **Notifications** — Recent macOS notification banners
- **System & Hardware Banners:** AirPods/Bluetooth connection alerts, battery & charging status, Focus (Do Not Disturb) status, screenshot previews, and lock screen media widget.

## Requirements

- **macOS 14.0 (Sonoma)** or later
- **Xcode** (required for SwiftUI macros and building the app bundle)

## Build & Install

```bash
# Build and install to /Applications/RuneIsland.app
./build.sh

# Build only (outputs to build/app.noindex/RuneIsland.app)
./build.sh --no-install
```

To package a distributable `.dmg` installer:

```bash
./Scripts/make-dmg.sh
```

## Permissions

Depending on the features you enable, macOS may ask for:
- **Automation (Apple Events)** — To read and control Spotify / Apple Music
- **Audio Capture** — For the real-time audio spectrum visualizer (audio is processed in memory and never recorded or saved)
- **Bluetooth** — For AirPods and Bluetooth device banners
- **Calendars & Location** — For upcoming events and local weather in the Today tab
- **Accessibility / Full Disk Access** — Optional, for reading system notifications and Focus status
