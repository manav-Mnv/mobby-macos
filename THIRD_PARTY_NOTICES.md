# Third-Party Notices & Attributions

**Mobby (macOS)** is licensed under the **GNU General Public License v3.0 (GPL-3.0)**.
See [LICENSE](LICENSE) for the full license text.

This repository preserves a strict 3-layer separation so open-source integrations stay cleanly isolated behind Mobby protocols:

1. **Bottom Layer (Isolated OSS Adapters):** `Sources/Mobby/Adapters/`, `Sources/Mobby/Media/`, `Sources/Mobby/SkyLight/`
2. **Middle Layer (Mobby Core):** `Sources/MobbyCore/` + `DesignSystem/tokens.json` + unified `MobbyStateMachine`
3. **Top Layer (Apple-Native SwiftUI Surfaces):** `Sources/Mobby/UI/` (macOS 26 Liquid Glass with macOS 14–15 `Material` fallback)

---

## Permissive & Copyleft Open-Source References / Adapters

| Component / Repository | Upstream License | How Mobby Uses / Adapts It | Notes & Attribution Obligations |
| :--- | :--- | :--- | :--- |
| **[`MrKai77/DynamicNotchKit`](https://github.com/MrKai77/DynamicNotchKit)** | MIT | Notch geometry calculation (`NSScreen.auxiliaryTopLeftArea` / `safeAreaInsets.top`) and `.floating` capsule layout on notchless Macs and external displays. | Keep MIT copyright & permission notice when incorporating upstream source. |
| **[`Lakr233/SkyLightWindow`](https://github.com/Lakr233/SkyLightWindow)** | MIT | Isolated Lock Screen overlay presenter behind `LockScreenPresenter` (`Sources/Mobby/SkyLight/`) using lazy `dlopen`/`dlsym`. | Keep MIT copyright & permission notice when incorporating upstream source. |
| **[`ungive/mediaremote-adapter`](https://github.com/ungive/mediaremote-adapter)** | BSD-3-Clause | macOS 15.4+ Now Playing & transport control bridge executed via `/usr/bin/perl` and bundled as `MediaRemoteAdapter.framework`. | Preserve full BSD-3-Clause copyright notice, conditions, and disclaimer in source & binary distributions. |
| **[`Lakr233/ColorfulX`](https://github.com/Lakr233/ColorfulX)** | MIT | Animated multi-point ambient album-art glow concept (`AmbientMeshGlowView`). | Keep MIT copyright & permission notice when incorporating upstream source. |
| **[`Boris-Em/ColorKit`](https://github.com/Boris-Em/ColorKit)** | MIT | Dominant color palette extraction and WCAG contrast luminance calculations (`ColorPaletteExtractor`). | Keep MIT copyright & permission notice when incorporating upstream source. |
| **[`twostraws/Inferno`](https://github.com/twostraws/Inferno)** (`Variablur`) | MIT | Progressive edge blur / masked gradient fade concept for scrolling synced lyrics (`ProgressiveEdgeBlur`). | Keep MIT copyright & permission notice when incorporating upstream source. |
| **[`edespino/mac-visualizer`](https://github.com/edespino/mac-visualizer)** | Apache-2.0 | Zero-driver Core Audio Process Tap + Accelerate `vDSP` FFT audio spectrum visualizer adapter behind `AudioSpectrumSource`. | Apache-2.0 is GPL-3.0 compatible; **preserve upstream `NOTICE` file** and copyright headers if vendoring upstream files. |
| **[`aviwad/LyricFever`](https://github.com/aviwad/LyricFever)** | MIT | Low-CPU LRCLIB lyrics clock scheduling & word-by-word timing design. **`NetEaseEapiClient.swift` is explicitly excluded.** | Never include unofficial NetEase/QQ scrapers in default builds. Preserve MIT notice if copying upstream code. |
| **[`wzk112/LyricsX-Next`](https://github.com/wzk112/LyricsX-Next)** | MPL-2.0 | Enhanced LRC word-by-word timing model and HDR sustained-note glow cue pattern. | MPL-2.0 is file-level copyleft and compatible with GPL-3.0 combined works; keep MPL-2.0 headers on any modified/copied MPL files and share source for those files. |
| **[`jackson-storm/DynamicNotch`](https://github.com/jackson-storm/DynamicNotch)** | GPL-3.0 | Spring physics (`0.8` damping), `1.07` hover scale, and capsule/metaball merge transition feel configured in `DesignSystem/tokens.json`. | GPL-3.0 compatible with Mobby's GPL-3.0 license. |
| **[`MrKai77/Luminare`](https://github.com/MrKai77/Luminare)** | BSD-3-Clause | Translucent grouped settings card aesthetic (`SettingsView`). | Preserve BSD-3-Clause notice if incorporating upstream source. |

---

## Permission-Only / Non-GPL Components (NOT Redistributable)

> [!CAUTION]
> **DO NOT commit or push any files in this section to a public GitHub repository or redistribute them inside public DMG / Homebrew releases.**

The repository maintainer has **direct author permission for personal use only** for the following restricted items. They are **not** licensed under GPL-3.0 and **not** present in this public repository:

- **`applemusic-like-lyrics`** (author permission — personal use only)
- **`Tuneful`** (author permission — personal use only)
- **Atoll brand assets** (logos, icons, trademarks — personal use only)

### Isolation Rule
- Keep any personal-use-only assets or source files strictly inside the gitignored **`PrivateAssets/`** directory at the repository root (or match `*.private.*`).
- `.gitignore` blocks `PrivateAssets/` and `*.private.*` automatically, but always verify `git status` before pushing publicly.
- If a public fork or contributor builds Mobby, all public features compile and run with **zero** dependency on `PrivateAssets/`.

---

## Public API / Data Services

- **[LRCLIB](https://lrclib.net)** — crowdsourced, zero-key synced lyrics API. Mobby identifies itself using the `Lrclib-App-Id` header configured in `Config/Info.plist`.
