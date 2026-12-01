# Antigravity Desktop Widget

> A **100% local, ToS-safe** native desktop widget and minimalist menu bar monitor for Google Antigravity — built as a clean reference implementation and **Bring-Your-Own-Agent (BYOA)** blueprint.

[English](README.md) · [简体中文](README.zh-CN.md) · [Agent Adaptation Spec (`AGENT_ADAPT.md`)](AGENT_ADAPT.md)

<p align="center">
  <img src="assets/preview.png" alt="Antigravity Desktop Widget Preview" width="100%" />
</p>

---

## Positioning & Target Audience

This project is designed for a specific, practical need: **glanceable Antigravity usage monitoring without compromising account safety or desktop focus.**

### Who This Is For
- **Security- and ToS-conscious Antigravity users** who want live visibility into rolling 24h consumption and 5h/7d quota pacing — without OAuth credential extraction, undocumented local RPC probing, or CDP injection.
- **macOS desktop users** who want usage stats embedded cleanly into the native desktop widget layer (alongside Apple's own widgets) plus a minimal menu bar indicator, rather than an intrusive floating overlay.
- **Agent-native developers** who prefer a clean, zero-dependency reference codebase plus a structured adaptation spec (`AGENT_ADAPT.md`) that their own coding agent can tailor directly to their screen layout, language, quota tier, or OS.

### Recommended Environment & Tested Baseline

| Dimension | Recommended / Tested | Notes |
| :--- | :--- | :--- |
| **Reference Implementation OS** | **macOS 14 Sonoma or newer** (tested on macOS 26/27) | Uses native AppKit + SwiftUI (`NSVisualEffectView`, `kCGDesktopIconWindowLevel + 2`) |
| **CPU Architecture** | **Apple Silicon (`arm64`)** primary; Intel (`x86_64`) supported | `build.sh` auto-detects `uname -m` |
| **Build Toolchain** | **Xcode Command Line Tools** (`swiftc`) only | Zero npm/Node/Electron dependencies; full Xcode IDE not required |
| **Supported Antigravity Clients** | **Antigravity 2.0 Desktop**, **Antigravity IDE**, **Antigravity CLI** | Reads standard `~/.gemini/*/brain/<id>/.system_generated/logs/transcript.jsonl` |
| **Windows / Linux** | **Port via your own Agent** | No prebuilt Windows/Linux binaries; `AGENT_ADAPT.md` provides the full data contract and porting hints |

---

## Why Local Read-Only?

Many third-party monitors rely on reading OAuth tokens, calling undocumented internal Language Server RPCs, or launching Electron with `--remote-debugging-port` for CDP script injection. This project makes a deliberate architectural trade-off for **zero-risk compliance and zero footprint**:

| Dimension | Typical Third-Party Monitors | This Project |
| :--- | :---: | :---: |
| Reads local `transcript.jsonl` only | Partial | **Yes (100% read-only)** |
| Touches OAuth tokens / binaries / cloud endpoints | Sometimes / High Risk | **Never** |
| Probes undocumented local RPC / `csrfToken` | Usually | **Never** |
| Opens `--remote-debugging-port` / CDP injection | Usually | **Never** |
| Outbound network requests | Yes | **Zero (100% offline)** |
| Desktop behavior | Floating window or IDE injection | **Embedded at native macOS desktop widget layer** |
| Runtime dependencies | Node / npm / Electron | **Zero (native Swift binary)** |

### Key Capabilities
- **True Desktop-Layer Embedding**: Sits at the exact same window layer as macOS Notification Center desktop widgets (`kCGDesktopIconWindowLevel + 2`). Always behind normal app windows, invisible to Dock and `Cmd+Tab`, drag anywhere to reposition.
- **Side-by-Side Dual Rings & Clean Reset Ratios**: Displays large side-by-side **5h** and **7d** progress rings (no redundant linear bars) for both `Gemini Models` and `Claude & GPT`, paired with crisp reset labels (`Reset 4h22m/5h`, `Reset 6d23h/7d`).
- **Minimalist Menu Bar Entry**: A compact dynamic vector ring + single metric (`5h Lowest %`, `7d Lowest %`, or `24h Tokens`). Click for the full popover breakdown; right-click for quick actions.
- **Multi-Session Safe 24h & 7d Analytics**: Deliberately skips flaky single-conversation context tracking (which jumps unpredictably when juggling parallel chats) in favor of reliable cross-session rolling **24h** & **7d** token totals, average cache hit rate, and per-model breakdown.
- **One-Click Local Budget Calibration**: Enter the remaining `%` from Antigravity's official `Settings → Models` view once to align local percentage estimates with your account tier.

---

## Quick Start

### Option 1: Hand It to Your Agent (Recommended — BYOA Workflow)

Rather than shipping brittle universal installers for every resolution, widget stack, and language, this repository is structured as a **reference blueprint** for your coding agent to adapt cleanly to your machine.

Paste this into Antigravity, Claude Code, Cursor, or your preferred agent:

```text
Clone https://github.com/Shadow51nger/antigravity-desktop-widget, read AGENT_ADAPT.md, and adapt, localize (to my preferred language), build, and install it for my machine and desktop layout.
```

*(Note: The included macOS SwiftUI reference UI defaults to Simplified Chinese strings; your agent can localize it to English or any other language in seconds while adapting your desktop coordinates.)*

### Option 2: Direct Build on macOS

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/Shadow51nger/antigravity-desktop-widget.git
cd antigravity-desktop-widget
chmod +x build.sh
./build.sh
open ~/Applications/AntigravityUsageWidget.app
```

---

## Scope & Data Boundaries

By design, this widget stays **strictly local and offline**:
- **Exact metrics**: Rolling 24h / 7d token totals, average cache hit rate, turn counts, and per-model breakdowns are read directly from local transcripts across all parallel conversations.
- **Estimated & calibratable metrics**: Because server-side quota ceilings are not written to disk, 5h / 7d remaining percentages are computed locally from weighted token consumption (`input + output + 0.1 × cache_read`) and can be calibrated anytime in the popover.
- **Single-machine scope**: Usage from other devices signed into the same Google account does not appear in this machine's local logs.

---

## Maintenance Model & License

This repository is maintained as a **clean, self-contained reference blueprint**, not a multi-platform commercial product. You get working, audited code and an explicit adaptation contract; your own agent handles per-machine customization and future tweaks.

Licensed under the [MIT License](LICENSE).
