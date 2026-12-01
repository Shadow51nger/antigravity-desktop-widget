import SwiftUI
import AppKit

@MainActor
final class PopoverUIState: ObservableObject {
    @Published var showCalibration = false
    @Published var breakdownScope: Int = 0 // 0 = 24h, 1 = 7 Days
    @Published var officialGemini5hInput: String = ""
    @Published var officialGemini7dInput: String = ""
    @Published var officialClaude5hInput: String = ""
    @Published var officialClaude7dInput: String = ""
    @Published var calibrationMessage: String = ""
}

struct MenuBarPopoverView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var settings: WidgetSettings
    @ObservedObject var uiState = PopoverUIState()
    var onResetPosition: () -> Void
    var onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    summary24hCard
                    groupQuotaCard(
                        title: "Gemini Models",
                        stats5h: store.snapshot.gemini5h,
                        stats7d: store.snapshot.gemini7d,
                        rem5h: store.gemini5hRemaining,
                        rem7d: store.gemini7dRemaining
                    )
                    groupQuotaCard(
                        title: "Claude & GPT",
                        stats5h: store.snapshot.claude5h,
                        stats7d: store.snapshot.claude7d,
                        rem5h: store.claude5hRemaining,
                        rem7d: store.claude7dRemaining
                    )
                    modelBreakdownCard
                    preferencesCard
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
            .frame(maxHeight: 510)

            Divider()

            footerControls
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
        }
        .padding(.top, 12)
        .frame(width: 374)
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(store.snapshot.isRecentlyActive ? Color.green : Color.secondary.opacity(0.5))
                        .frame(width: 7, height: 7)
                    Text("Antigravity 实时用量")
                        .font(.system(size: 14, weight: .semibold))
                }
                Text("本地只读统计 · 扫描 \(store.snapshot.scannedFilesCount) 个会话日志")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button {
                store.refreshNow()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("立即刷新本地日志")
        }
        .padding(.horizontal, 14)
    }

    private var summary24hCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("近 24 小时总览")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(store.snapshot.last24hSessionsCount) 个会话 · \(store.snapshot.last24hCalls) 轮")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 12) {
                metricCell(
                    label: "24h 总 Token",
                    value: UsageFormatter.formatTokens(store.snapshot.last24hTotalTokens)
                )
                Divider().frame(height: 24).opacity(0.45)
                metricCell(
                    label: "有效消耗",
                    value: UsageFormatter.formatTokens(store.snapshot.last24hEffectiveTokens)
                )
                Divider().frame(height: 24).opacity(0.45)
                metricCell(
                    label: "综合缓存命中",
                    value: "\(Int(round(store.snapshot.last24hCacheHitRate * 100)))%"
                )
            }
        }
        .padding(11)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func metricCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func groupQuotaCard(
        title: String,
        stats5h: GroupWindowStats,
        stats7d: GroupWindowStats,
        rem5h: Double,
        rem7d: Double
    ) -> some View {
        let now = Date()

        let reset5h: String = {
            if let end = stats5h.cycleEnd, end > now {
                let dur = UsageFormatter.formatCompactCountdown(until: end, now: now)
                let clock = UsageFormatter.formatClockTime(end)
                return "刷新 \(dur)/5h (\(clock))"
            }
            return "满额 · 5h 周期"
        }()

        let reset7d: String = {
            if let end = stats7d.cycleEnd, end > now {
                let dur = UsageFormatter.formatCompactCountdown(until: end, now: now)
                return "刷新 \(dur)/7d"
            }
            return "满额 · 7d 周期"
        }()

        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("5h \(stats5h.calls) 轮 · 7d \(stats7d.calls) 轮")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 10) {
                popoverRingCell(
                    title: "5h 余量",
                    resetText: reset5h,
                    burnText: "有效 \(UsageFormatter.formatTokens(stats5h.effectiveBurnTokens))",
                    remaining: rem5h
                )

                Divider()
                    .frame(height: 40)
                    .opacity(0.45)

                popoverRingCell(
                    title: "7d 余量",
                    resetText: reset7d,
                    burnText: "有效 \(UsageFormatter.formatTokens(stats7d.effectiveBurnTokens))",
                    remaining: rem7d
                )
            }
        }
        .padding(11)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func popoverRingCell(
        title: String,
        resetText: String,
        burnText: String,
        remaining: Double
    ) -> some View {
        HStack(spacing: 9) {
            QuotaRingView(
                fraction: remaining,
                size: 40,
                lineWidth: 3.8,
                trackColor: Color.primary.opacity(0.11),
                textColor: .primary,
                fontSize: 10.5
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                Text(resetText)
                    .font(.system(size: 9.8).monospacedDigit())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(burnText)
                    .font(.system(size: 9.5).monospacedDigit())
                    .foregroundColor(.secondary.opacity(0.85))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var modelBreakdownCard: some View {
        let items = uiState.breakdownScope == 0 ? store.snapshot.modelBreakdown24h : store.snapshot.modelBreakdown7d
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("模型消耗明细")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Picker("", selection: $uiState.breakdownScope) {
                    Text("近 24 小时").tag(0)
                    Text("近 7 天").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 148)
                .controlSize(.small)
            }

            if items.isEmpty {
                Text("该时段暂无本地调用记录")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            } else {
                ForEach(items.prefix(6)) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(UsageFormatter.formatShortModel(item.model))
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                            Text("输入 \(UsageFormatter.formatTokens(item.inputTokens)) · 缓存 \(UsageFormatter.formatTokens(item.cacheReadTokens)) · 输出 \(UsageFormatter.formatTokens(item.outputTokens))")
                                .font(.system(size: 9.8).monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(UsageFormatter.formatTokens(item.totalTokens))
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            Text("\(item.calls) 轮")
                                .font(.system(size: 9.8).monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(11)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("在桌面底层显示小组件", isOn: $settings.showDesktopWidget)
                .font(.system(size: 12))
                .toggleStyle(.switch)
                .controlSize(.small)

            Toggle("开机自动启动", isOn: $settings.launchAtLogin)
                .font(.system(size: 12))
                .toggleStyle(.switch)
                .controlSize(.small)

            HStack {
                Text("菜单栏显示")
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: $settings.menuBarMode) {
                    ForEach(MenuBarDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 145)
                .controlSize(.small)
            }

            DisclosureGroup("按官方 % 校准 / 微调预算", isExpanded: $uiState.showCalibration) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("对照官方 Settings → Models 填入当前看到的剩余 %（留空跳过），点击校准即可自动反推预算刻度：")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)

                    HStack(spacing: 8) {
                        calibrationField(title: "Gemini 5h %", text: $uiState.officialGemini5hInput, placeholder: "如 99")
                        calibrationField(title: "Gemini 7d %", text: $uiState.officialGemini7dInput, placeholder: "如 100")
                    }
                    HStack(spacing: 8) {
                        calibrationField(title: "Claude 5h %", text: $uiState.officialClaude5hInput, placeholder: "如 64")
                        calibrationField(title: "Claude 7d %", text: $uiState.officialClaude7dInput, placeholder: "如 82")
                    }

                    HStack {
                        Button("一键反推校准") {
                            applyOfficialCalibration()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        if !uiState.calibrationMessage.isEmpty {
                            Text(uiState.calibrationMessage)
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                    }

                    Divider().opacity(0.5)

                    budgetRow(label: "Gemini 5h 满池", value: $settings.gemini5hBudgetM, step: 5.0)
                    budgetRow(label: "Gemini 7d 满池", value: $settings.gemini7dBudgetM, step: 25.0)
                    budgetRow(label: "Claude/GPT 5h 满池", value: $settings.claude5hBudgetM, step: 0.5)
                    budgetRow(label: "Claude/GPT 7d 满池", value: $settings.claude7dBudgetM, step: 1.0)
                }
                .padding(.top, 4)
            }
            .font(.system(size: 11.5, weight: .medium))
        }
        .padding(11)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func calibrationField(title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .font(.system(size: 11).monospacedDigit())
        }
    }

    private func applyOfficialCalibration() {
        var updated: [String] = []

        if let val = Double(uiState.officialGemini5hInput.trimmingCharacters(in: .whitespaces)),
           let budget = settings.calibrateBudget(usedEffective: store.snapshot.gemini5h.effectiveBurnTokens, officialRemainingPercent: val) {
            settings.gemini5hBudgetM = budget
            updated.append("G5h→\(String(format: "%.1fM", budget))")
        }
        if let val = Double(uiState.officialGemini7dInput.trimmingCharacters(in: .whitespaces)),
           let budget = settings.calibrateBudget(usedEffective: store.snapshot.gemini7d.effectiveBurnTokens, officialRemainingPercent: val) {
            settings.gemini7dBudgetM = budget
            updated.append("G7d→\(String(format: "%.1fM", budget))")
        }
        if let val = Double(uiState.officialClaude5hInput.trimmingCharacters(in: .whitespaces)),
           let budget = settings.calibrateBudget(usedEffective: store.snapshot.claude5h.effectiveBurnTokens, officialRemainingPercent: val) {
            settings.claude5hBudgetM = budget
            updated.append("C5h→\(String(format: "%.1fM", budget))")
        }
        if let val = Double(uiState.officialClaude7dInput.trimmingCharacters(in: .whitespaces)),
           let budget = settings.calibrateBudget(usedEffective: store.snapshot.claude7d.effectiveBurnTokens, officialRemainingPercent: val) {
            settings.claude7dBudgetM = budget
            updated.append("C7d→\(String(format: "%.1fM", budget))")
        }

        if updated.isEmpty {
            uiState.calibrationMessage = "请输入 1~99 之间的剩余 %（且对应时段有本地消耗）"
        } else {
            uiState.calibrationMessage = "已校准: " + updated.joined(separator: ", ")
            uiState.officialGemini5hInput = ""
            uiState.officialGemini7dInput = ""
            uiState.officialClaude5hInput = ""
            uiState.officialClaude7dInput = ""
        }
    }

    private func budgetRow(label: String, value: Binding<Double>, step: Double) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Spacer()
            Stepper(value: value, in: 0.2...2000.0, step: step) {
                Text(String(format: "%.1fM", value.wrappedValue))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .frame(width: 54, alignment: .trailing)
            }
            .controlSize(.small)
        }
    }

    private var footerControls: some View {
        HStack {
            Button("重置桌面位置") {
                onResetPosition()
            }
            .buttonStyle(.link)
            .font(.system(size: 11.5))

            Spacer()

            Button("退出") {
                onQuit()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }
}
