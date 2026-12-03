<div align="center">
  <img src="Resources/AppIcon-1024.png" width="128" height="128" alt="RuneIsland App Icon" />
  <h1>RuneIsland</h1>
  <p><strong>A Dynamic Island for your Mac — music, lyrics, notifications, timers, clipboard and system activity in one fluid, native macOS island.</strong></p>
  <p>Built with Swift, SwiftUI and AppKit. Works as a pill-shaped <em>Dynamic Island</em> on any display, or hugs the <em>notch</em> on MacBook Pro / Air.</p>

  <p>
    <a href="https://github.com/rumeinn0/runeisland/releases/latest"><b>Download</b></a>
    &nbsp;·&nbsp;
    <a href="#features">Features</a>
    &nbsp;·&nbsp;
    <a href="#build-from-source">Build</a>
    &nbsp;·&nbsp;
    <a href="#permissions">Permissions</a>
  </p>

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

<p align="center">
  <img src="docs/images/expanded-panel.png" width="860" alt="RuneIsland expanded music panel with Liquid Glass controls" />
</p>

> **Languages:** English (default), Türkçe, Deutsch, Français, Español, 日本語 and 简体中文 — switch any time in Settings › General › Language.

---

## Highlights

- **Two looks, one app** — a floating *Dynamic Island* pill, or a *Notch* style that melts into the MacBook notch with soft, continuous-curve edges.
- **Liquid Glass design** — glass tab bar, glass volume / brightness sliders and transport controls on macOS 26 and later, with an automatic material fallback on macOS 14–15.
- **Music that feels alive** — Spotify and Apple Music, artwork-tinted glow, a live audio equalizer and synced, karaoke-style lyrics.
- **Everything in one place** — clipboard history, notification history, file shelf, timers, calendar and weather behind eight swipeable tabs.
- **System activity, reimagined** — iPhone-style notification cards, AirPods battery rings, screen-recording indicator, screenshot actions, charging, Focus and lock/unlock animations.
- **Self-updating** — checks GitHub Releases, verifies checksums and relaunches itself.

---

## Gallery

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/notch-mode.png" alt="Notch mode" /><br />
      <sub><b>Notch mode</b> — attaches to the MacBook notch</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/today-panel.png" alt="Today panel" /><br />
      <sub><b>Today</b> — clock, weather and upcoming events</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/clipboard-history.png" alt="Clipboard history" /><br />
      <sub><b>Clipboard history</b> — pin and reuse recent items</sub>
    </td>
    <td align="center">
      <img src="docs/images/notification-history.png" alt="Notification history" /><br />
      <sub><b>Notification history</b> — kept for up to 30 days</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/notification-banner.png" alt="Notification banner" /><br />
      <sub><b>Notifications</b> — iPhone-style card with the app icon</sub>
    </td>
    <td align="center">
      <img src="docs/images/bluetooth-airpods.png" alt="AirPods battery" /><br />
      <sub><b>AirPods</b> — connection popup with battery rings</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/screenshot-banner.png" alt="Screenshot banner" /><br />
      <sub><b>Screenshots</b> — copy, reveal in Finder or drop onto the shelf</sub>
    </td>
    <td align="center">
      <img src="docs/images/timer-island.png" alt="Timer and Pomodoro" /><br />
      <sub><b>Timer &amp; Pomodoro</b> — stopwatch, countdown and focus sessions</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/live-activities.png" alt="Live activities" /><br />
      <sub><b>Live activities</b> — recording, meeting countdown, lock &amp; unlock</sub>
    </td>
    <td align="center">
      <img src="docs/images/side-hud.png" width="150" alt="Side HUD" /><br />
      <sub><b>Side HUD</b> — replaces the macOS volume / brightness overlay</sub>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="68%">
      <img src="docs/images/lyrics-fullscreen.png" alt="Fullscreen lyrics" /><br />
      <sub><b>Fullscreen lyrics</b> — synced, word-by-word karaoke highlighting</sub>
    </td>
    <td align="center" width="32%">
      <img src="docs/images/settings.png" alt="Settings" /><br />
      <sub><b>Settings</b> — live preview of the island</sub>
    </td>
  </tr>
</table>

---

## Features

### Island &amp; Notch
- **Dynamic Island** on flat displays and **Notch** style on notched MacBooks — the notch style uses continuous (squircle) corners and drops shadows and borders at rest, so the edges blend into the hardware.
- Spring animations everywhere, with adjustable speed and bounce, corner radius, width, height and top margin.
- Trackpad gestures to expand and collapse the island, haptic feedback, and automatic hiding in full screen.
- Choose which display hosts the island: automatic (notched display first), built-in or main.

### Music
- Controls **Spotify** and **Apple Music**, with an output-device switcher, a progress scrubber and glass volume / brightness sliders right in the panel.
- Accent colors and a soft ambient glow are taken from the album artwork.
- A real-time audio equalizer driven by system audio (processed in memory; never recorded or stored).

### Lyrics
- Synced lyrics fetched from [LRCLIB](https://lrclib.net) with smart matching, per-song timing offset and a one-tap *reset sync*.
- Karaoke-style word highlighting in a dedicated window or full screen, plus a lyrics widget for the lock screen.
- Shareable lyric cards.

### Eight-tab expanded panel
| Tab | What it does |
| --- | --- |
| **Music** | Playback, scrubbing, output switching, volume &amp; brightness |
| **Lyrics** | Live synced lyrics inside the island |
| **Today** | Clock, local weather and upcoming calendar events |
| **Shortcuts** | One-tap system actions |
| **Stopwatch &amp; Timer** | Stopwatch, countdown timer and Pomodoro dots |
| **File Shelf** | Temporary drag-and-drop shelf |
| **Clipboard** | Persistent history with pinning, images and quick copy |
| **Notifications** | Persistent history of recent macOS notifications |

### System activity
- **Notifications** — mirrored into the island as an iPhone-style card with the sending app's icon, and kept in a persistent history.
- **Screen recording &amp; screenshots** — a live recording timer, and a screenshot preview with copy, reveal-in-Finder and add-to-shelf actions.
- **AirPods &amp; Bluetooth** — connection popups with left / right / case battery rings.
- **Charging, Focus (Do Not Disturb), lock &amp; unlock** — each with its own animation, including a Face&nbsp;ID-style lock that lifts its shackle.
- **Calendar** — meeting reminders and a countdown to the next event.
- **Side HUD** — a minimal edge bar for volume and brightness (left, right, top or bottom) with a numeric readout, replacing the default macOS overlays.

### Customization &amp; updates
- iOS-style settings with a live, auto-playing preview of the island.
- Show or hide tabs, pick the media source, tune animations, theme color and the lock-screen widget.
- **Built-in auto-updater** — checks GitHub Releases from **Settings › General**, verifies `SHA256SUMS.txt`, preserves code-signing permissions across updates and relaunches seamlessly.

---

## Download &amp; Install

Download the latest `.dmg` installer (with `SHA256SUMS.txt`) from [GitHub Releases](https://github.com/rumeinn0/runeisland/releases/latest). Every push to `main` automatically builds and publishes a new release.

Once installed, RuneIsland checks for updates automatically in **Settings › General › Version & Updates**.

---

## Build from Source

### Requirements
- **macOS 14.0 (Sonoma)** or later
- **Xcode** (required for SwiftUI macros and building the `.app` bundle)
- Liquid Glass effects need the macOS 26 SDK; older SDKs build with the material fallback.

### Commands

```bash
# Build and install to /Applications/RuneIsland.app
./build.sh

# Build only (outputs to build/app.noindex/RuneIsland.app)
./build.sh --no-install

# Package a distributable .dmg installer
./Scripts/make-dmg.sh
```

### Regenerating the screenshots
The images in `docs/images` are rendered by the app itself from built-in demo data (a fictional track and original sample lyrics) — no real music, notifications or clipboard contents are used:

```bash
swift build -c release
.build/release/NewRuneIsland --snapshot /tmp/runeisland-shots
```

---

## Permissions

Depending on the features you enable, macOS may ask for:
- **Automation (Apple Events)** — Read and control Spotify / Apple Music
- **Audio Capture** — Real-time audio spectrum visualizer (processed in memory; never recorded or saved)
- **Bluetooth** — AirPods and Bluetooth device banners
- **Calendars &amp; Location** — Upcoming events and local weather in the Today tab
- **Accessibility / Full Disk Access** — Optional, for reading system notifications and Focus status

RuneIsland has no analytics or telemetry. Its only network requests are lyrics ([LRCLIB](https://lrclib.net)), weather ([Open-Meteo](https://open-meteo.com)), update checks (GitHub Releases) and album artwork URLs reported by your music app.
