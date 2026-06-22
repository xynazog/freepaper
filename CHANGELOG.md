# Changelog

All notable changes to MattePaper are documented here. This project follows
[Semantic Versioning](https://semver.org/) and
[Keep a Changelog](https://keepachangelog.com/).

## [0.1.0] — Unreleased

First public build.

### Added
- Menu-bar agent app (no Dock icon) with a single settings popover.
- Subtle paper-grain screen overlay to soften glare, with adjustable intensity
  (15%–30%).
- Texture catalog: Classic Matte, Whisper Weave, Sunbaked Parchment, Saddle Linen,
  Painter's Press, Vellum Mist, and Carbon Ledger (Mulberry Veil and Monastic Felt
  reserved as "coming soon").
- Global toggle hotkey (⌥⌘P).
- Snooze for 5 / 15 / 30 minutes with auto-restore.
- Per-display enable/disable.
- "Hide for apps" — auto-removes the overlay when a chosen app is frontmost.
- Scheduling: off, custom on/off times, or circadian sunrise/sunset (CoreLocation
  with a manual coordinate fallback).
- Pause on battery and Launch at login (via `SMAppService`).
- Settings persistence across launches.
