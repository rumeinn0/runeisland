<div align="center">
  <img src="Resources/AppIcon-1024.png" width="128" height="128" alt="RuneIsland App Icon" />
  <h1>RuneIsland</h1>
  <p><strong>A native macOS Dynamic Island &amp; Notch companion built with Swift, SwiftUI, and AppKit.</strong></p>

  <p>
    <a href="https://github.com/rumeinn0/runeisland/actions/workflows/release.yml">
      <img src="https://github.com/rumeinn0/runeisland/actions/workflows/release.yml/badge.svg" alt="Continuous Release" />
    </a>
    <a href="https://github.com/rumeinn0/runeisland/releases/latest">
      <img src="https://img.shields.io/github/v/release/rumeinn0/runeisland?color=blue" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-black" alt="macOS 14.0+" />
    <img src="https://img.shields.io/badge/Swift-5.9-orange" alt="Swift 5.9" />
  </p>
</div>

> **Note:** The application UI and system permission prompts are currently in Turkish.

---

## Screenshots

| Expanded Panel | Live Notifications |
| :---: | :---: |
| ![Expanded Panel](docs/images/expanded-panel.png) | ![Notifications](docs/images/notification-banner.png) |

| AirPods &amp; Bluetooth | Calendar Reminders |
| :---: | :---: |
| ![AirPods & Bluetooth](docs/images/bluetooth-airpods.png) | ![Calendar Event](docs/images/calendar-event.png) |

| Countdown Timer | Side Volume &amp; Brightness HUD |
| :---: | :---: |
| ![Timer](docs/images/timer-island.png) | <img src="docs/images/side-hud.png" width="150" alt="Side HUD" /> |

---

## Features

- **Dynamic Island &amp; Notch Modes** — Seamlessly hugs the MacBook notch or floats as a pill-shaped Dynamic Island on flat displays, with smooth spring animations and trackpad gestures.
- **Media &amp; Live Audio Spectrum** — Controls **Spotify** and **Apple Music**, adapts accent colors to album artwork, and renders a real-time audio equalizer.
- **Synchronized Lyrics &amp; Karaoke** — Dedicated lyrics window with live synced scrolling and shareable lyric cards.
- **Custom Side HUD** — Replaces the default macOS volume and brightness overlays with a minimal edge bar (left, right, top, or bottom).
- **8-Tab Expanded Panel**
  - **Music** — Playback controls, progress scrubbing, and audio output switcher
  - **Lyrics** — Live synced lyrics view
  - **Today** — Local weather and upcoming calendar events
  - **Shortcuts** — Quick system actions
  - **Stopwatch &amp; Timer** — Built-in stopwatch and countdown timer
  - **File Shelf** — Temporary drag-and-drop file shelf
  - **Clipboard History** — Pin and reuse recent clipboard items
  - **Notifications** — Recent macOS notification banners
- **System &amp; Hardware Banners** — AirPods/Bluetooth connection popups, battery &amp; charging alerts, Focus (Do Not Disturb) status, screenshot previews, and lock screen media widget.
- **Built-in Auto-Updater** — Checks GitHub Releases automatically from **Ayarlar › Genel**, verifies `SHA256SUMS.txt`, preserves code-signing permissions across updates, and relaunches seamlessly.

---

## Download &amp; Install

Download the latest `.dmg` installer (with `SHA256SUMS.txt`) from [GitHub Releases](https://github.com/rumeinn0/runeisland/releases/latest). Every push to `main` automatically builds and publishes a new release.

Once installed, RuneIsland checks for updates automatically in **Ayarlar › Genel › Sürüm ve Güncellemeler**.

---

## Build from Source

### Requirements
- **macOS 14.0 (Sonoma)** or later
- **Xcode** (required for SwiftUI macros and building the `.app` bundle)

### Commands

```bash
# Build and install to /Applications/RuneIsland.app
./build.sh

# Build only (outputs to build/app.noindex/RuneIsland.app)
./build.sh --no-install

# Package a distributable .dmg installer
./Scripts/make-dmg.sh
```

---

## Permissions

Depending on the features you enable, macOS may ask for:
- **Automation (Apple Events)** — Read and control Spotify / Apple Music
- **Audio Capture** — Real-time audio spectrum visualizer (processed in memory; never recorded or saved)
- **Bluetooth** — AirPods and Bluetooth device banners
- **Calendars &amp; Location** — Upcoming events and local weather in the Today tab
- **Accessibility / Full Disk Access** — Optional, for reading system notifications and Focus status
