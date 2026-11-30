import Foundation

enum ModelGroup: String, CaseIterable, Identifiable {
    case gemini = "Gemini Models"
    case claudeGpt = "Claude & GPT"

    var id: String { rawValue }
}

enum MenuBarDisplayMode: String, CaseIterable, Identifiable {
    case context = "context"
    case fiveHourLowest = "5hLowest"
    case last24hTokens = "last24h"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .context: return "当前上下文 %"
        case .fiveHourLowest: return "5h 最低余量 %"
        case .last24hTokens: return "24h Token"
        }
    }
}

struct UsageStepRecord {
    let conversationId: String
    let timestamp: Date
    let model: String
    let group: ModelGroup
    let inputTokens: Int64
    let cacheReadTokens: Int64
    let outputTokens: Int64
    let status: String

    /// Effective context size of this single call
    var contextTokens: Int64 { inputTokens + cacheReadTokens }

    /// Weighted billable-like tokens: uncached input + output + 0.1 * cache read
    var effectiveBurnTokens: Int64 {
        inputTokens + outputTokens + (cacheReadTokens / 10)
    }

    /// Raw total tokens processed
    var totalTokens: Int64 { inputTokens + cacheReadTokens + outputTokens }
}

struct GroupWindowStats {
    var inputTokens: Int64 = 0
    var cacheReadTokens: Int64 = 0
    var outputTokens: Int64 = 0
    var effectiveBurnTokens: Int64 = 0
    var calls: Int = 0
    var cycleStart: Date? = nil
    var cycleEnd: Date? = nil

    var totalTokens: Int64 { inputTokens + cacheReadTokens + outputTokens }

    mutating func add(_ rec: UsageStepRecord) {
        inputTokens += rec.inputTokens
        cacheReadTokens += rec.cacheReadTokens
        outputTokens += rec.outputTokens
        effectiveBurnTokens += rec.effectiveBurnTokens
        calls += 1
    }
}

struct ModelBreakdownItem: Identifiable {
    let model: String
    let group: ModelGroup
    let calls: Int
    let inputTokens: Int64
    let cacheReadTokens: Int64
    let outputTokens: Int64
    let effectiveBurnTokens: Int64

    var id: String { model }
    var totalTokens: Int64 { inputTokens + cacheReadTokens + outputTokens }
}

struct ActiveSessionInfo {
    let conversationId: String
    let model: String
    let group: ModelGroup
    let lastTimestamp: Date
    let contextTokens: Int64
    let contextLimit: Int64
    let cacheHitRate: Double
    let isLive: Bool
    let sessionSteps: Int
    let sessionTotalTokens: Int64

    var contextUsedFraction: Double {
        guard contextLimit > 0 else { return 0 }
        return min(1.0, max(0.0, Double(contextTokens) / Double(contextLimit)))
    }
}

struct UsageSnapshot {
    var lastUpdated: Date = Date()
    var activeSession: ActiveSessionInfo? = nil
    var activeConversationsCount: Int = 0
    var scannedFilesCount: Int = 0

    var gemini5h: GroupWindowStats = GroupWindowStats()
    var gemini7d: GroupWindowStats = GroupWindowStats()
    var claude5h: GroupWindowStats = GroupWindowStats()
    var claude7d: GroupWindowStats = GroupWindowStats()

    var last24hTotalTokens: Int64 = 0
    var last24hEffectiveTokens: Int64 = 0
    var last24hCalls: Int = 0

    var weekTotalTokens: Int64 = 0
    var weekCalls: Int = 0

    var modelBreakdown24h: [ModelBreakdownItem] = []
    var modelBreakdown7d: [ModelBreakdownItem] = []
}

@MainActor
final class WidgetSettings: ObservableObject {
    static let shared = WidgetSettings()

    private let defaults = UserDefaults.standard
    private let currentBudgetSchemaVersion = 2

    @Published var showDesktopWidget: Bool {
        didSet { defaults.set(showDesktopWidget, forKey: "showDesktopWidget") }
    }

    @Published var menuBarMode: MenuBarDisplayMode {
        didSet { defaults.set(menuBarMode.rawValue, forKey: "menuBarMode") }
    }

    /// Reference local budgets (effective burn tokens, in Millions) for progress rings
    @Published var gemini5hBudgetM: Double {
        didSet { defaults.set(gemini5hBudgetM, forKey: "gemini5hBudgetM") }
    }
    @Published var gemini7dBudgetM: Double {
        didSet { defaults.set(gemini7dBudgetM, forKey: "gemini7dBudgetM") }
    }
    @Published var claude5hBudgetM: Double {
        didSet { defaults.set(claude5hBudgetM, forKey: "claude5hBudgetM") }
    }
    @Published var claude7dBudgetM: Double {
        didSet { defaults.set(claude7dBudgetM, forKey: "claude7dBudgetM") }
    }

    @Published var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: "launchAtLogin")
            LaunchAgentManager.setEnabled(launchAtLogin)
        }
    }

    private init() {
        let savedVersion = defaults.integer(forKey: "budgetSchemaVersion")
        if savedVersion < currentBudgetSchemaVersion {
            // Migrate from uncalibrated v1 defaults to realistic calibrated defaults
            defaults.set(50.0, forKey: "gemini5hBudgetM")
            defaults.set(250.0, forKey: "gemini7dBudgetM")
            defaults.set(5.4, forKey: "claude5hBudgetM")
            defaults.set(10.8, forKey: "claude7dBudgetM")
            defaults.set(MenuBarDisplayMode.context.rawValue, forKey: "menuBarMode")
            defaults.set(currentBudgetSchemaVersion, forKey: "budgetSchemaVersion")
        }

        if defaults.object(forKey: "showDesktopWidget") == nil {
            self.showDesktopWidget = true
        } else {
            self.showDesktopWidget = defaults.bool(forKey: "showDesktopWidget")
        }

        let rawMode = defaults.string(forKey: "menuBarMode") ?? MenuBarDisplayMode.context.rawValue
        self.menuBarMode = MenuBarDisplayMode(rawValue: rawMode) ?? .context

        let g5 = defaults.double(forKey: "gemini5hBudgetM")
        self.gemini5hBudgetM = g5 > 0 ? g5 : 50.0

        let g7 = defaults.double(forKey: "gemini7dBudgetM")
        self.gemini7dBudgetM = g7 > 0 ? g7 : 250.0

        let c5 = defaults.double(forKey: "claude5hBudgetM")
        self.claude5hBudgetM = c5 > 0 ? c5 : 5.4

        let c7 = defaults.double(forKey: "claude7dBudgetM")
        self.claude7dBudgetM = c7 > 0 ? c7 : 10.8

        self.launchAtLogin = LaunchAgentManager.isEnabled()
    }

    func remainingFraction(usedEffective: Int64, budgetMillions: Double) -> Double {
        let budget = max(1000.0, budgetMillions * 1_000_000.0)
        let usedFrac = Double(usedEffective) / budget
        return min(1.0, max(0.0, 1.0 - usedFrac))
    }

    /// Infer implied pool budget (in Millions) from observed official remaining percentage
    func calibrateBudget(usedEffective: Int64, officialRemainingPercent: Double) -> Double? {
        guard usedEffective > 0 else { return nil }
        let usedFrac = (100.0 - officialRemainingPercent) / 100.0
        guard usedFrac >= 0.005, usedFrac <= 0.995 else { return nil }
        let inferredM = (Double(usedEffective) / usedFrac) / 1_000_000.0
        return min(2000.0, max(0.2, (inferredM * 10.0).rounded() / 10.0))
    }

    func savedWindowOrigin() -> NSPoint? {
        guard defaults.object(forKey: "widgetOriginX") != nil,
              defaults.object(forKey: "widgetOriginY") != nil else {
            return nil
        }
        return NSPoint(
            x: defaults.double(forKey: "widgetOriginX"),
            y: defaults.double(forKey: "widgetOriginY")
        )
    }

    func saveWindowOrigin(_ point: NSPoint) {
        defaults.set(point.x, forKey: "widgetOriginX")
        defaults.set(point.y, forKey: "widgetOriginY")
    }

    func clearSavedWindowOrigin() {
        defaults.removeObject(forKey: "widgetOriginX")
        defaults.removeObject(forKey: "widgetOriginY")
    }
}

enum LaunchAgentManager {
    static let label = "com.local.antigravity-usage-widget"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var appExecutablePath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let bundled = "\(home)/Applications/AntigravityUsageWidget.app/Contents/MacOS/AntigravityUsageWidget"
        if FileManager.default.fileExists(atPath: bundled) {
            return bundled
        }
        return Bundle.main.executablePath ?? bundled
    }

    static func isEnabled() -> Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) {
        let fm = FileManager.default
        if enabled {
            let dir = plistURL.deletingLastPathComponent()
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let plist: [String: Any] = [
                "Label": label,
                "ProgramArguments": [appExecutablePath],
                "RunAtLoad": true,
                "KeepAlive": false,
                "ProcessType": "Interactive",
            ]
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: plistURL, options: .atomic)
            }
        } else {
            try? fm.removeItem(at: plistURL)
        }
    }
}

enum UsageFormatter {
    static func formatTokens(_ value: Int64) -> String {
        let absVal = Double(abs(value))
        let sign = value < 0 ? "-" : ""
        if absVal >= 1_000_000_000 {
            return String(format: "%@%.2fB", sign, absVal / 1_000_000_000.0)
        } else if absVal >= 1_000_000 {
            return String(format: "%@%.2fM", sign, absVal / 1_000_000.0)
        } else if absVal >= 1_000 {
            return String(format: "%@%.1fK", sign, absVal / 1_000.0)
        }
        return "\(value)"
    }

    static func formatShortModel(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("gemini-4-neon") || lower.contains("gemini-4.0-neon") {
            return "Gemini 4 Neon"
        }
        if lower.contains("gemini-4-hydrogen") {
            return "Gemini 4 Hydrogen"
        }
        if lower.contains("gemini-4-argon") {
            return "Gemini 4 Argon"
        }
        if lower.contains("gemini-4-carbon") {
            return "Gemini 4 Carbon"
        }
        if lower.contains("gemini-3") {
            return raw.replacingOccurrences(of: "-", with: " ").capitalized
        }
        if lower.contains("claude-opus") || lower.contains("claude-sonnet") {
            return cleanClaudeName(raw)
        }
        if raw.count > 24 {
            return String(raw.prefix(22)) + "…"
        }
        return raw
    }

    private static func cleanClaudeName(_ raw: String) -> String {
        let parts = raw.split(separator: "-").map(String.init)
        if parts.count >= 4, parts[0].lowercased() == "claude" {
            let family = parts[1].capitalized
            if Int(parts[2]) != nil, Int(parts[3]) != nil {
                return "Claude \(family) \(parts[2]).\(parts[3])"
            }
            return "Claude \(family) \(parts[2])"
        }
        return raw.replacingOccurrences(of: "-", with: " ").capitalized
    }

    static func formatRemainingDuration(until target: Date, now: Date = Date()) -> String {
        let secs = max(0, Int(target.timeIntervalSince(now)))
        let days = secs / 86400
        let hours = (secs % 86400) / 3600
        let mins = (secs % 3600) / 60
        if days > 0 {
            return "\(days)天 \(hours)小时"
        } else if hours > 0 {
            return "\(hours)小时 \(mins)分"
        } else if mins > 0 {
            return "\(mins)分钟"
        } else {
            return "<1分钟"
        }
    }

    static func formatCompactCountdown(until target: Date, now: Date = Date()) -> String {
        let secs = max(0, Int(target.timeIntervalSince(now)))
        let days = secs / 86400
        let hours = (secs % 86400) / 3600
        let mins = (secs % 3600) / 60
        if days > 0 {
            return "\(days)d\(hours)h"
        } else if hours > 0 {
            return "\(hours)h\(mins)m"
        } else {
            return "\(max(1, mins))m"
        }
    }

    static func formatClockTime(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df.string(from: date)
    }

    static func contextLimitForModel(_ model: String) -> Int64 {
        let lower = model.lowercased()
        if lower.contains("gemini") {
            return 1_000_000
        }
        if lower.contains("gpt-5") || lower.contains("gpt-4.1") {
            return 1_000_000
        }
        return 200_000
    }
}
