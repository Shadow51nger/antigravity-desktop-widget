# Agent Adaptation Guide (`AGENT_ADAPT.md`)

> **To the coding agent reading this file:**
> This repository is intentionally published as a **Bring-Your-Own-Agent (BYOA) Reference Blueprint**, not a universally packaged shrink-wrap product. The author provides a clean, working macOS SwiftUI/AppKit reference implementation and the exact local data contract below. Your job is to inspect **this user's machine**, adapt the code if needed, build it locally, and verify it works cleanly for them.

---

## 1. Hard Compliance & Security Guardrails (DO NOT VIOLATE)

When adapting or extending this project, **never** introduce any of the following behaviors:

- **NO OAuth / credential extraction**: Do not read Google OAuth tokens, refresh tokens, keychains, or extract `client_id` / `client_secret` from Antigravity binaries.
- **NO undocumented local RPC / daemon probing**: Do not read `~/.gemini/*/daemon/hub_*.json`, extract `csrfToken`, or call internal Language Server RPC endpoints.
- **NO CDP injection or launcher modification**: Do not add `--remote-debugging-port` to Antigravity/IDE/VS Code launchers, and do not inject scripts into Electron windows.
- **NO network traffic**: The widget must remain **100% local, read-only, and offline**.

If the user asks for exact cloud remaining percentages, explain honestly that local read-only files do not store server-side quota ceilings, and offer the built-in **one-click calibration** against the user's own Settings → Models view instead.

---

## 2. Local Data Contract

### Log Locations
Scan read-only JSONL files under:
- `~/.gemini/antigravity/brain/<conversation-id>/.system_generated/logs/transcript.jsonl`
- `~/.gemini/antigravity-cli/brain/<conversation-id>/.system_generated/logs/transcript.jsonl`
- `~/.gemini/antigravity-ide/brain/<conversation-id>/.system_generated/logs/transcript.jsonl`

*(On Windows, `~` resolves to `%USERPROFILE%`.)*

### Relevant JSONL Fields
Only lines containing `input_tokens` or `output_tokens` represent model steps:

```json
{
  "step_index": 4,
  "type": "PLANNER_RESPONSE",
  "status": "DONE",
  "created_at": "2026-11-30T13:25:02Z",
  "model": "claude-opus-5-5-medium",
  "input_tokens": 8856,
  "cache_read_tokens": 20719,
  "output_tokens": 480
}
```

### Derived Metrics & Algorithms
1. **Model Grouping**:
   - `Gemini Models`: model string contains `gemini`, `neon`, `hydrogen`, `argon`, or `carbon` (case-insensitive).
   - `Claude & GPT`: all other models (e.g., `claude-*`, `gpt-*`).
2. **Rolling 24-Hour Aggregate (Multi-Session Safe)**:
   - Intentionally avoids showing a single "current conversation context" bar (which jumps unpredictably when a user switches across parallel chats).
   - Instead aggregates across all local conversations over `[now - 24h, now]`: total tokens (`input + cache_read + output`), effective burn, turn count, active session count, and aggregate cache hit rate (`cache_read / max(1, input + cache_read)`).
3. **Effective Burn Proxy**:
   - `effective_burn = input_tokens + output_tokens + floor(cache_read_tokens / 10)`
   - Used against user-calibratable per-group budgets to estimate remaining `%`.
4. **Dual Fixed-Cycle Refresh Estimation (5h & 7d)**:
   - Sort each group's records chronologically.
   - Start a cycle at the first record `t0`, ending at `t0 + duration` (`5h` or `7d`).
   - Accumulate all records with `timestamp < cycleEnd`; when a record arrives at `timestamp >= cycleEnd`, open a new cycle `[timestamp, timestamp + duration)`.
   - If `now >= cycleEnd`, the cycle has refreshed (usage resets to `0`, remaining `100%`).
   - Display both windows with large side-by-side ring gauges (no redundant horizontal bars) and clean reset labels (e.g., `Reset 4h22m/5h`, `Reset 6d23h/7d` / `刷新 4h22m/5h`, `刷新 6d23h/7d`).

---

## 3. Step-by-Step Adaptation Playbook

### Step 1: Inspect the User's Machine
- Check OS (`macOS` vs `Windows` vs `Linux`), CPU architecture (`arm64` vs `x86_64`), and toolchain (`swiftc --version` on macOS).
- Inspect 1–2 existing `transcript.jsonl` files (read-only) to confirm the directory exists and the field names haven't drifted in a newer Antigravity release. If new model prefixes appeared, update `classifyGroup(_:)` and `formatShortModel(_:)` in `Sources/TranscriptScanner.swift` & `Sources/UsageModel.swift`.

### Step 2: macOS Adaptation (Reference Implementation Included)
The reference implementation in `Sources/` requires **only macOS 14+ and Xcode Command Line Tools (`swiftc`)** — zero third-party packages, zero Xcode IDE required (it intentionally avoids `@State` SwiftUI macros so CLT-only machines compile cleanly).

Customize these points for the user's setup before building:
1. **Desktop Position & Layer** (`Sources/AppDelegate.swift`):
   - `desktopLayer = Int(CGWindowLevelForKey(.desktopIconWindow)) + 2` matches macOS Notification Center desktop widgets (`layer -2147483601`).
   - Run a quick `CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)` check for `layer < 0` to see where the user's existing Apple desktop widgets sit, and adjust `defaultTopLeftOrigin()` (`x`, `yFromTop`) so it sits cleanly without overlap.
2. **Language / Copy**:
   - Default UI strings are Simplified Chinese. If the user prefers English (or another language), translate the UI strings in `Sources/DesktopWidgetView.swift`, `Sources/MenuBarPopoverView.swift`, `Sources/UsageModel.swift`, and `Sources/AppDelegate.swift`.
3. **Budget Calibration**:
   - Default budgets (`Gemini 5h: 50M / 7d: 250M`, `Claude & GPT 5h: 5.4M / 7d: 10.8M`) reflect one reference account. If the user shares their current official `Settings → Models` remaining percentages, either pre-fill calibrated budgets in `Sources/UsageModel.swift` or guide them to use the popover's built-in **One-Click Calibration**.
4. **Build & Verify**:
   ```bash
   chmod +x build.sh
   ./build.sh
   open ~/Applications/AntigravityUsageWidget.app
   ```
   Verify the process is running with low CPU and its window sits at desktop layer (`layer < 0`).

### Step 3: Porting to Windows or Linux (If Not on macOS)
Do **not** ask the author for a Windows/Linux build — port the thin UI shell directly using Section 2's Data Contract:
- **Windows**: Build a lightweight desktop-layer widget (e.g., WPF / WinUI 3 / Tauri anchored to desktop `WorkerW` or `HWND_BOTTOM`, plus a system tray `NotifyIcon`). Read `%USERPROFILE%\.gemini\antigravity\brain\*\*.jsonl`.
- **Linux**: Build a Wayland `wlr-layer-shell` (`background` / `bottom` layer) widget, an X11 `_NET_WM_WINDOW_TYPE_DESKTOP` window, or a Waybar / Polybar / GNOME Shell indicator module reading `~/.gemini/antigravity/brain/*/.system_generated/logs/transcript.jsonl`.

---

## 4. Architecture Map (Reference macOS Implementation)

| File | Responsibility |
| :--- | :--- |
| `Sources/UsageModel.swift` | Data structs, `UserDefaults` settings, budget calibration math, LaunchAgent helper, formatters |
| `Sources/TranscriptScanner.swift` | Background read-only JSONL scanner with `(mtime, size)` incremental cache and fixed-cycle (5h/7d) simulator |
| `Sources/UsageStore.swift` | `@MainActor` polling coordinator (3s interval) bridging scanner and SwiftUI views |
| `Sources/DesktopWidgetView.swift` | Frosted-glass Apple-widget-style desktop card (`NSVisualEffectView`, progress rings, slim bars, 24h total, context bar) |
| `Sources/MenuBarPopoverView.swift` | Detailed popover (active session, 5h/7d groups with refresh ETA, 24h/7d model breakdown, one-click calibration, settings) |
| `Sources/AppDelegate.swift` | Desktop-layer `NSPanel` host, drag-to-reposition persistence, minimalist menu bar `NSStatusItem` with vector ring icon |
| `build.sh` | Zero-dependency `swiftc` compiler and `.app` bundle packager (auto-detects `arm64` / `x86_64`) |
