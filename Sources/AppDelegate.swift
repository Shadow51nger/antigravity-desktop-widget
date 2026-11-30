import AppKit
import SwiftUI
import Combine

final class DesktopWidgetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var desktopPanel: DesktopWidgetPanel?
    private let store = UsageStore.shared
    private let desktopUIState = DesktopWidgetUIState()
    private let popoverUIState = PopoverUIState()
    private var cancellables = Set<AnyCancellable>()

    private let widgetSize = NSSize(width: 340, height: 198)

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hide Dock icon; live strictly as a desktop widget + menu bar utility
        NSApp.setActivationPolicy(.accessory)

        setupMenuBar()
        setupPopover()
        setupDesktopPanel()

        store.onUpdate = { [weak self] in
            self?.updateStatusBarVisual()
        }

        store.settings.$showDesktopWidget
            .receive(on: DispatchQueue.main)
            .sink { [weak self] show in
                self?.applyDesktopWidgetVisibility(show)
            }
            .store(in: &cancellables)

        store.startPolling()
        updateStatusBarVisual()
    }

    // MARK: - Menu Bar (Top-Right Entry)

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.action = #selector(handleStatusBarClick(_:))
        button.target = self
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func handleStatusBarClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover(sender)
            return
        }
        if event.type == .rightMouseUp {
            showContextMenu(from: sender)
        } else {
            togglePopover(sender)
        }
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let toggleItem = NSMenuItem(
            title: store.settings.showDesktopWidget ? "隐藏桌面小组件" : "显示桌面小组件",
            action: #selector(toggleDesktopWidgetAction),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        let resetItem = NSMenuItem(
            title: "重置桌面位置到左上角",
            action: #selector(resetDesktopPositionAction),
            keyEquivalent: ""
        )
        resetItem.target = self
        menu.addItem(resetItem)

        let refreshItem = NSMenuItem(
            title: "立即刷新",
            action: #selector(refreshNowAction),
            keyEquivalent: ""
        )
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 Antigravity 用量小组件",
            action: #selector(quitAppAction),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleDesktopWidgetAction() {
        store.settings.showDesktopWidget.toggle()
    }

    @objc private func resetDesktopPositionAction() {
        resetDesktopWidgetPosition()
    }

    @objc private func refreshNowAction() {
        store.refreshNow()
    }

    @objc private func quitAppAction() {
        NSApp.terminate(nil)
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(
                store: store,
                settings: store.settings,
                uiState: popoverUIState,
                onResetPosition: { [weak self] in self?.resetDesktopWidgetPosition() },
                onQuit: { NSApp.terminate(nil) }
            )
        )
    }

    private func togglePopover(_ sender: NSView?) {
        if popover.isShown {
            popover.performClose(sender)
        } else if let button = statusItem.button {
            store.refreshNow()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func openPopoverFromDesktopWidget() {
        guard let button = statusItem.button else { return }
        if !popover.isShown {
            store.refreshNow()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func updateStatusBarVisual() {
        guard let button = statusItem?.button else { return }

        let ringFraction: Double
        let isRemaining: Bool
        let labelText: String

        switch store.settings.menuBarMode {
        case .fiveHourLowest:
            ringFraction = store.lowest5hRemaining
            isRemaining = true
            labelText = " \(Int(round(ringFraction * 100)))%"
        case .context:
            ringFraction = store.activeContextUsed
            isRemaining = false
            labelText = " \(Int(round(ringFraction * 100)))%"
        case .last24hTokens:
            ringFraction = store.lowest5hRemaining
            isRemaining = true
            labelText = " \(UsageFormatter.formatTokens(store.snapshot.last24hTotalTokens))"
        }

        button.image = drawMenuBarRingIcon(fraction: ringFraction, isRemaining: isRemaining)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
        ]
        button.attributedTitle = NSAttributedString(string: labelText, attributes: attrs)
        button.toolTip = "Antigravity 实时用量（左键展开详情，右键菜单）"
    }

    private func drawMenuBarRingIcon(fraction: Double, isRemaining: Bool) -> NSImage {
        let size = NSSize(width: 15, height: 15)
        let clamped = min(1.0, max(0.0, fraction))

        let color: NSColor
        if isRemaining {
            if clamped > 0.40 { color = NSColor(srgbRed: 0.22, green: 0.84, blue: 0.44, alpha: 1.0) }
            else if clamped > 0.15 { color = NSColor(srgbRed: 1.0, green: 0.68, blue: 0.14, alpha: 1.0) }
            else { color = NSColor(srgbRed: 1.0, green: 0.32, blue: 0.28, alpha: 1.0) }
        } else {
            if clamped < 0.60 { color = NSColor(srgbRed: 0.22, green: 0.84, blue: 0.44, alpha: 1.0) }
            else if clamped < 0.85 { color = NSColor(srgbRed: 1.0, green: 0.68, blue: 0.14, alpha: 1.0) }
            else { color = NSColor(srgbRed: 1.0, green: 0.32, blue: 0.28, alpha: 1.0) }
        }

        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = 5.3
            let lineWidth: CGFloat = 2.1

            // Subtle track ring
            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
            track.lineWidth = lineWidth
            NSColor.labelColor.withAlphaComponent(0.28).setStroke()
            track.stroke()

            // Active progress arc (clockwise from 12 o'clock)
            if clamped > 0.005 {
                let startAngle: CGFloat = 90
                let endAngle: CGFloat = 90 - CGFloat(clamped) * 360
                let arc = NSBezierPath()
                arc.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
                arc.lineWidth = lineWidth
                arc.lineCapStyle = .round
                color.setStroke()
                arc.stroke()
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: - Desktop Layer Widget Panel

    private func defaultTopLeftOrigin() -> NSPoint {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080)
        // Pixel-aligned with native Apple desktop widgets (Notification Center layer -2147483601):
        // Native widgets sit at X=8..368 with ~10pt inner padding => visual X=18, Width=340, row2 visual bottom ~388
        let x = frame.minX + 18
        let yFromTop: CGFloat = 404
        let y = max(frame.minY + 90, frame.maxY - yFromTop - widgetSize.height)
        return NSPoint(x: x, y: y)
    }

    private func setupDesktopPanel() {
        let origin = store.settings.savedWindowOrigin() ?? defaultTopLeftOrigin()
        let rect = NSRect(origin: origin, size: widgetSize)

        let panel = DesktopWidgetPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        // Exact same desktop widget layer as macOS Notification Center desktop widgets (-2147483601)
        let desktopLayer = Int(CGWindowLevelForKey(.desktopIconWindow)) + 2
        panel.level = NSWindow.Level(rawValue: desktopLayer)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isExcludedFromWindowsMenu = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = true
        panel.delegate = self

        let hosting = NSHostingView(
            rootView: DesktopWidgetView(
                store: store,
                uiState: desktopUIState,
                onOpenPopover: { [weak self] in
                    self?.openPopoverFromDesktopWidget()
                }
            )
        )
        hosting.frame = NSRect(origin: .zero, size: widgetSize)
        panel.contentView = hosting

        self.desktopPanel = panel
        applyDesktopWidgetVisibility(store.settings.showDesktopWidget)
    }

    private func applyDesktopWidgetVisibility(_ show: Bool) {
        guard let panel = desktopPanel else { return }
        if show {
            panel.orderBack(nil)
        } else {
            panel.orderOut(nil)
        }
    }

    func resetDesktopWidgetPosition() {
        store.settings.clearSavedWindowOrigin()
        let origin = defaultTopLeftOrigin()
        desktopPanel?.setFrameOrigin(origin)
        if store.settings.showDesktopWidget {
            desktopPanel?.orderBack(nil)
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard let panel = desktopPanel else { return }
        store.settings.saveWindowOrigin(panel.frame.origin)
    }
}

@main
@MainActor
struct AntigravityUsageWidgetMain {
    private static let sharedDelegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = sharedDelegate
        app.run()
    }
}
