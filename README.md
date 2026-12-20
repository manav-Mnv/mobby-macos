# Mobby (macOS)

A free, open-source, privacy-first native macOS **Music + Synced Lyrics + Lock Screen** notch utility built with **Swift + SwiftUI + AppKit**.

- **License:** Apache-2.0 (clean-room original code; compatible with MIT `SkyLightWindow` and BSD-3-Clause `mediaremote-adapter`)
- **Minimum OS:** macOS 14 Sonoma (designed for macOS 14, 15 Sequoia, 26 Tahoe, and defensive forward-compatibility on macOS 27)
- **Zero Login / Zero Telemetry:** No accounts, no analytics, no Spotify `sp_dc` cookie scraping. The only outbound network calls are to [LRCLIB](https://lrclib.net) (and optional album artwork URLs emitted by Spotify).

---

## Features (v0.1)

1. **Adaptive Notch / Floating Island (`NSPanel`)**
   - Non-activating floating panel (`NSWindow.StyleMask.nonactivatingPanel`) across fullscreen Spaces.
   - Detects physical MacBook camera notch via `NSScreen.auxiliaryTopLeftArea` and `safeAreaInsets.top`; morphs into a detached floating capsule on notchless Macs and external monitors.
   - Defensively recovers across sleep/wake, display hot-plug, and Space changes (mitigating Boring Notch #336 & macOS 26 multi-monitor wake bugs).
2. **Core Media Engine (Spotify & Apple Music + Universal Players)**
   - Primary bridge: `ungive/mediaremote-adapter` via `/usr/bin/perl` (for macOS 15.4+ `mediaremoted` entitlement compatibility) with startup self-test.
   - Automatic fallback: **AppleScript** targeting **Spotify** and **Apple Music** (prefers whichever player is actively playing; defaults to Spotify when both are paused).
   - Monotonic-clock timeline interpolation (`PlaybackClock`) for smooth 60/120 Hz progress without polling drift.
3. **Synced Lyrics Engine (`LRCLIB`)**
   - 5-stage resolution pipeline: atomic disk cache (hits + 404 misses + offsets) → raw `/api/get` → deterministic Unicode NFKC/regex normalization (preserving `Live`/`Acoustic`/`Remix`/`Clean` flags) → `/api/search` scoring (`±2s` full score, hard reject `>10s`, timestamp validation) → plain-lyrics fallback.
   - `Lrclib-App-Id` header and `Retry-After` jittered backoff on `429`/`503`.
   - Click-to-seek, per-track `±0.1s` sync offset nudging, and single next-line OS timer (~0% idle CPU).
4. **Real Lock Screen Music + Lyrics Widget (`SkyLight`)**
   - All private `SkyLight.framework` calls are isolated in `Sources/Mobby/SkyLight/` and loaded **lazily via `dlopen` + `dlsym`** (never hard-linked).
   - Mounts per-display non-activating panels strictly between `com.apple.screenIsLocked` and `com.apple.screenIsUnlocked`.
   - Zero synthetic `CGEventTap`/`CGEventPost` media key injection (avoids macOS 26 Tahoe click-freeze regressions).
   - Off-main-thread `ImageIO` artwork downsampling to avoid fullscreen memory softlocks, plus optional Dark Frosted backdrop fallback.
5. **Phase 2 Ready Spotify Extras Protocol**
   - `SpotifyExtrasProvider` defines the opt-in BYO-Client-ID OAuth 2.0 PKCE (`http://127.0.0.1:<port>/callback`) contract for Like/Heart, Queue, and Shuffle/Repeat using surviving 2026 Personal-tier endpoints.

---

## Architecture

```
Sources/
├── MobbyCore/                 # Pure Swift (Foundation/CoreGraphics only; unit-testable)
│   ├── Models/                # TrackMetadata, PlaybackSnapshot, LyricLine, NotchGeometry
│   ├── Timing/                # Monotonic PlaybackClock + binary-search next-line scheduler
│   ├── Lyrics/                # TrackNormalizer, LRCParser, LyricsDiskCache, LRCLIBClient, LyricsService
│   ├── Media/                 # MediaBackend protocol & MediaRemoteAdapterJSONParser
│   └── Spotify/               # Phase 2 SpotifyExtrasProvider protocol
└── Mobby/                     # Native macOS AppKit + SwiftUI app
    ├── App/                   # MobbyApp, AppState
    ├── Media/                 # MediaRemoteAdapterBackend, AppleScriptMediaBackend, Coordinator
    ├── Window/                # NotchPanel, NotchWindowController, DisplayGeometryProvider
    ├── SkyLight/              # Isolated dlopen/dlsym SkyLightSymbols, SpaceManager, LockScreenController
    └── UI/                    # NotchRootView, Compact/Expanded, SyncedLyrics, LockScreenCard, ArtworkPipeline
```

---

## Building on macOS (or via GitHub Actions CI)

Because this workspace was scaffolded on Windows, `.github/workflows/macos-build.yml` runs on `macos-15` to:
1. Execute `swift test` for `MobbyCoreTests`.
2. Build `ungive/mediaremote-adapter` via `Scripts/fetch-mediaremote-adapter.sh`.
3. Generate `Mobby.xcodeproj` using `xcodegen generate`.
4. Compile `Mobby.app` (Release), inside-out ad-hoc sign (`Scripts/sign-inside-out.sh`), and package `dist/Mobby-<version>.dmg` + SHA-256 (`Scripts/package-dmg.sh`).

### Local macOS Build
```bash
brew install xcodegen cmake
bash Scripts/fetch-mediaremote-adapter.sh
xcodegen generate
open Mobby.xcodeproj
```

### Homebrew Tap Distribution
Update `Packaging/homebrew/mobby.rb` with your repository URL, release version, and the `.sha256` printed by CI, then publish it in your own `homebrew-mobby` tap repository.

---

## Notes & Known Caveats
- **Gatekeeper (before Developer ID notarization):** Ad-hoc CI builds require `xattr -dr com.apple.quarantine "/Applications/Mobby.app"` on first launch.
- **`mediaremote-adapter` verification:** Run `Scripts/fetch-mediaremote-adapter.sh` on macOS CI to verify the exact upstream CMake target output paths and `mediaremote-adapter.pl seek` unit expectations (seconds vs microseconds) against the pinned commit.
- **`SkyLight` Space level calibration:** Verify `SkyLightSymbols.lockScreenAbsoluteLevel` (`400`) on macOS 15, 26, and 27 hosts. If Apple changes private symbols in a future update, Mobby automatically disables the Lock Screen widget without crashing.
