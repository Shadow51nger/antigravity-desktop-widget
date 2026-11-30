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
                VStack(alignment: .leading, spacing: 12) {
                    activeSessionCard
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
            .frame(maxHeight: 500)

            Divider()

            footerControls
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
        }
        .padding(.top, 12)
        .frame(width: 372)
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle()
                        .fill((store.snapshot.activeSession?.isLive ?? false) ? Color.green : Color.secondary.opacity(0.5))
                        .frame(width: 7, height: 7)
                    Text("Antigravity 实时用量")
                        .font(.system(size: 14, weight: .semibold))
                }
                Text("近 24h \(UsageFormatter.formatTokens(store.snapshot.last24hTotalTokens)) (\(store.snapshot.last24hCalls) 轮) · 本地只读")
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

    private var activeSessionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("当前活跃会话")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if let s = store.snapshot.activeSession {
                    Text(UsageFormatter.formatShortModel(s.model))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }

            if let s = store.snapshot.activeSession {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("上下文占用")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(UsageFormatter.formatTokens(s.contextTokens)) / \(UsageFormatter.formatTokens(s.contextLimit))")
                                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                        }
                        SlimProgressBar(
                            fraction: s.contextUsedFraction,
                            isRemainingMode: false,
                            height: 4.5,
                            trackColor: Color.primary.opacity(0.10)
                        )
                        HStack {
                            Text("缓存命中 \(Int(round(s.cacheHitRate * 100)))%")
                            Text("·")
                            Text("本会话 \(s.sessionSteps) 轮 / \(UsageFormatter.formatTokens(s.sessionTotalTokens))")
                            Spacer()
                        }
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundColor(.secondary)
                    }

                    VStack(spacing: 2) {
                        QuotaRingView(
                            fraction: s.contextUsedFraction,
                            isRemainingMode: false,
                            size: 28,
                            lineWidth: 3.2,
                            trackColor: Color.primary.opacity(0.12)
                        )
                        Text("\(Int(round(s.contextUsedFraction * 100)))%")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    }
                }
            } else {
                Text("尚未检测到本地 transcript.jsonl 用量记录。")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
            }
        }
        .padding(11)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func groupQuotaCard(
        title: String,
        stats5h: GroupWindowStats,
        stats7d: GroupWindowStats,
        rem5h: Double,
        rem7d: Double
    ) -> some View {
        let now = Date()

        let detail7d: String = {
            if let end = stats7d.cycleEnd, end > now {
                let dur = UsageFormatter.formatRemainingDuration(until: end, now: now)
                return "预估 \(dur) 后刷新 · 本周期有效 \(UsageFormatter.formatTokens(stats7d.effectiveBurnTokens))"
            }
            return "当前 7 天周期暂无消耗"
        }()

        let detail5h: String = {
            if let end = stats5h.cycleEnd, end > now {
                let dur = UsageFormatter.formatRemainingDuration(until: end, now: now)
                let clock = UsageFormatter.formatClockTime(end)
                return "预估 \(dur) 后刷新（\(clock)）· 有效 \(UsageFormatter.formatTokens(stats5h.effectiveBurnTokens))"
            }
            return "当前 5 小时周期满额待触发"
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("5h \(stats5h.calls) 轮 · 7d \(stats7d.calls) 轮")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundColor(.secondary)
            }

            popoverLimitRow(
                label: "Weekly Limit Remaining（本地估算）",
                detail: detail7d,
                remaining: rem7d
            )

            Divider().opacity(0.5)

            popoverLimitRow(
                label: "Five Hour Limit Remaining（本地估算）",
                detail: detail5h,
                remaining: rem5h
            )
        }
        .padding(11)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func popoverLimitRow(label: String, detail: String, remaining: Double) -> some View {
        let pct = Int(round(min(1.0, max(0.0, remaining)) * 100))
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(size: 11.5, weight: .medium))
                    Text(detail)
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Text("\(pct)%")
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                QuotaRingView(
                    fraction: remaining,
                    isRemainingMode: true,
                    size: 22,
                    lineWidth: 2.8,
                    trackColor: Color.primary.opacity(0.12)
                )
            }
            SlimProgressBar(
                fraction: remaining,
                isRemainingMode: true,
                height: 3.5,
                trackColor: Color.primary.opacity(0.10)
            )
        }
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
