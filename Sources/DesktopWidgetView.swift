import SwiftUI
import AppKit

struct DesktopFrostBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.state = .active
    }
}

struct QuotaRingView: View {
    let fraction: Double // 0.0 ... 1.0
    let isRemainingMode: Bool // true: high is green; false (used): low is green
    var size: CGFloat = 22
    var lineWidth: CGFloat = 2.8
    var trackColor: Color = Color.white.opacity(0.20)

    private var clamped: Double {
        min(1.0, max(0.0, fraction))
    }

    private var ringColor: Color {
        if isRemainingMode {
            if clamped > 0.40 { return Color(red: 0.24, green: 0.84, blue: 0.45) }
            if clamped > 0.15 { return Color(red: 1.0, green: 0.68, blue: 0.15) }
            return Color(red: 1.0, green: 0.33, blue: 0.28)
        } else {
            if clamped < 0.60 { return Color(red: 0.24, green: 0.84, blue: 0.45) }
            if clamped < 0.85 { return Color(red: 1.0, green: 0.68, blue: 0.15) }
            return Color(red: 1.0, green: 0.33, blue: 0.28)
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(trackColor, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(clamped))
                .stroke(
                    ringColor,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.35), value: clamped)
        }
        .frame(width: size, height: size)
    }
}

struct SlimProgressBar: View {
    let fraction: Double
    let isRemainingMode: Bool
    var height: CGFloat = 3.5
    var trackColor: Color = Color.white.opacity(0.16)

    private var clamped: Double { min(1.0, max(0.0, fraction)) }

    private var barColor: Color {
        if isRemainingMode {
            if clamped > 0.40 { return Color(red: 0.24, green: 0.84, blue: 0.45) }
            if clamped > 0.15 { return Color(red: 1.0, green: 0.68, blue: 0.15) }
            return Color(red: 1.0, green: 0.33, blue: 0.28)
        } else {
            if clamped < 0.60 { return Color(red: 0.24, green: 0.84, blue: 0.45) }
            if clamped < 0.85 { return Color(red: 1.0, green: 0.68, blue: 0.15) }
            return Color(red: 1.0, green: 0.33, blue: 0.28)
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)
                Capsule()
                    .fill(barColor)
                    .frame(width: max(height, geo.size.width * CGFloat(clamped)))
                    .animation(.easeInOut(duration: 0.35), value: clamped)
            }
        }
        .frame(height: height)
    }
}

@MainActor
final class DesktopWidgetUIState: ObservableObject {
    @Published var isHovered = false
}

struct DesktopWidgetView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var uiState = DesktopWidgetUIState()
    var onOpenPopover: () -> Void

    private var activeModelLabel: String {
        if let s = store.snapshot.activeSession {
            return UsageFormatter.formatShortModel(s.model)
        }
        return "暂无活跃会话"
    }

    private var isLive: Bool {
        store.snapshot.activeSession?.isLive ?? false
    }

    private func subtitleForGroup(stats5h: GroupWindowStats, rem7d: Double) -> String {
        let rem7dPct = Int(round(min(1.0, max(0.0, rem7d)) * 100))
        if let end = stats5h.cycleEnd, end > Date() {
            let cd = UsageFormatter.formatCompactCountdown(until: end)
            return "约 \(cd) 刷新 · 7d 余 \(rem7dPct)%"
        }
        return "满额待触发 · 7d 余 \(rem7dPct)%"
    }

    var body: some View {
        ZStack {
            DesktopFrostBackground()
            Color.black.opacity(0.18)

            VStack(alignment: .leading, spacing: 10) {
                // Header
                HStack(spacing: 6) {
                    Circle()
                        .fill(isLive ? Color(red: 0.24, green: 0.86, blue: 0.46) : Color.white.opacity(0.45))
                        .frame(width: 7, height: 7)
                        .shadow(color: isLive ? Color(red: 0.24, green: 0.86, blue: 0.46).opacity(0.7) : .clear, radius: 3)

                    Text("Antigravity")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)

                    Text(activeModelLabel)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.86))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Capsule())
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if uiState.isHovered {
                        Button(action: onOpenPopover) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white.opacity(0.85))
                                .padding(4)
                                .background(Color.white.opacity(0.14))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("打开详细面板与设置")
                    } else {
                        Text("24h \(UsageFormatter.formatTokens(store.snapshot.last24hTotalTokens))")
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundColor(.white.opacity(0.78))
                    }
                }

                // Group 1: Gemini Models
                desktopQuotaRow(
                    title: "Gemini Models",
                    subtitle: subtitleForGroup(stats5h: store.snapshot.gemini5h, rem7d: store.gemini7dRemaining),
                    remainingFraction: store.gemini5hRemaining
                )

                // Group 2: Claude & GPT
                desktopQuotaRow(
                    title: "Claude & GPT",
                    subtitle: subtitleForGroup(stats5h: store.snapshot.claude5h, rem7d: store.claude7dRemaining),
                    remainingFraction: store.claude5hRemaining
                )

                Divider()
                    .background(Color.white.opacity(0.16))

                // Current Context Window Footer
                if let s = store.snapshot.activeSession {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("当前上下文")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white.opacity(0.82))
                            Text("\(UsageFormatter.formatTokens(s.contextTokens)) / \(UsageFormatter.formatTokens(s.contextLimit))")
                                .font(.system(size: 10.5, weight: .regular).monospacedDigit())
                                .foregroundColor(.white.opacity(0.68))
                            Spacer()
                            Text("缓存 \(Int(round(s.cacheHitRate * 100)))%")
                                .font(.system(size: 10, weight: .medium).monospacedDigit())
                                .foregroundColor(.white.opacity(0.72))
                            Text("\(Int(round(s.contextUsedFraction * 100)))%")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundColor(.white)
                        }
                        SlimProgressBar(fraction: s.contextUsedFraction, isRemainingMode: false, height: 3.5)
                    }
                } else {
                    HStack {
                        Text("等待本地会话日志…")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.65))
                        Spacer()
                        Text("本地只读")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .frame(width: 340, height: 198)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                uiState.isHovered = hovering
            }
        }
    }

    @ViewBuilder
    private func desktopQuotaRow(title: String, subtitle: String, remainingFraction: Double) -> some View {
        let pct = Int(round(min(1.0, max(0.0, remainingFraction)) * 100))
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 10.5, weight: .regular).monospacedDigit())
                        .foregroundColor(.white.opacity(0.74))
                        .lineLimit(1)
                }
                Spacer()
                Text("\(pct)%")
                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(.white)
                QuotaRingView(
                    fraction: remainingFraction,
                    isRemainingMode: true,
                    size: 21,
                    lineWidth: 2.7
                )
            }
            SlimProgressBar(fraction: remainingFraction, isRemainingMode: true, height: 3.0)
        }
    }
}
