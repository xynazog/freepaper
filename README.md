# MattePaper

A tiny macOS menu-bar utility that overlays a subtle, paper-like grain across your
screen to soften glare and take the harsh edge off bright displays — like reading
off matte paper instead of a lightbox.

MattePaper runs as a menu-bar agent (no Dock icon, no main window). Everything
lives in a single popover.

## Features

- **Seven paper textures** — Classic Matte, Whisper Weave, Sunbaked Parchment,
  Saddle Linen, Painter's Press, Vellum Mist, and Carbon Ledger — each a different
  grain and warmth, plus more on the way.
- **Adjustable intensity** from 15% to 30%.
- **Global toggle hotkey:** <kbd>⌥⌘P</kbd>.
- **Snooze** for 5 / 15 / 30 minutes, then auto-restore.
- **Per-display control** — turn the overlay on or off independently on each screen.
- **Hide for specific apps** — auto-removes the overlay when a chosen app is frontmost.
- **Scheduling** — off, a custom on/off time window, or a circadian
  sunrise/sunset schedule (uses your location, with a manual lat/long fallback).
- **Pause on battery** and **Launch at login**.

Settings persist across launches via `UserDefaults`.

## Requirements

- macOS 13.0 (Ventura) or later
- Xcode 15+ (to build from source)

## Installing

1. Download `MattePaper-<version>.dmg` from the
   [latest release](../../releases/latest).
2. Open the `.dmg` and drag **MattePaper** into **Applications**.
3. Launch it. The icon appears in your menu bar; click it for all controls.

> **First launch — Gatekeeper.** Release builds are ad-hoc signed but **not
> notarized**, so macOS will warn that the app is from an unidentified developer.
> Right-click (or Control-click) the app in Applications and choose **Open**, then
> confirm. You only need to do this once. (Alternatively:
> `xattr -dr com.apple.quarantine /Applications/MattePaper.app`.)

Solar scheduling will request location access the first time you enable it; if you
deny it, you can enter coordinates manually.

## Building from source

```bash
git clone <this-repo-url>
cd freepaper
open MattePaper.xcodeproj   # then Build & Run in Xcode (⌘R)
```

Or build a distributable `.dmg` locally (same path CI uses):

```bash
scripts/make-dmg.sh           # writes dist/MattePaper-<version>.dmg
```

The script builds the `MattePaper` scheme in Release with `CODE_SIGNING_ALLOWED=NO`
and stages the app into a drag-to-install disk image.

## Releases & CI

Releases are produced by [`.github/workflows/release.yml`](.github/workflows/release.yml)
on a macOS runner:

- **Push a version tag** (e.g. `v0.1.0`) → the workflow builds the app, packages
  `MattePaper-<version>.dmg`, and publishes a GitHub Release with that `.dmg`
  attached. Release notes are taken from [`CHANGELOG.md`](CHANGELOG.md) plus the
  auto-generated commit list.
- **Run workflow manually** → builds and uploads the `.dmg` as a workflow
  artifact for testing, without publishing a release.

To cut a release:

```bash
# 1. Bump MARKETING_VERSION in the Xcode project and CFBundleShortVersionString,
#    and add a section to CHANGELOG.md.
# 2. Tag and push:
git tag v0.1.0
git push origin v0.1.0
```

No code-signing secrets are required — the runner builds the same ad-hoc-signed
artifact described under **Installing**.

## Project layout

```
MattePaper/
├── MattePaperApp.swift     # @main — MenuBarExtra entry point
├── Models/                 # AppState (orchestrator) + TextureKind catalog
├── UI/                     # Menu-bar popover and texture previews
├── Texture/                # Metal-backed texture recipes + engine
├── Overlay/                # Borderless click-through overlay windows
├── Automation/             # Schedule, solar, power, and location monitors
├── Hotkey/                 # Global ⌥⌘P toggle
└── Context/                # Frontmost-app exclusion
```

## License

See repository for license details.
