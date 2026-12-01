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
    let fraction: Double // 0.0 ... 1.0 remaining
    var size: CGFloat = 38
    var lineWidth: CGFloat = 3.6
    var trackColor: Color = Color.white.opacity(0.20)
    var textColor: Color = .white
    var fontSize: CGFloat = 10.5

    private var clamped: Double {
        min(1.0, max(0.0, fraction))
    }

    private var pct: Int {
        Int(round(clamped * 100))
    }

    private var ringColor: Color {
        if clamped > 0.40 { return Color(red: 0.24, green: 0.85, blue: 0.46) }
        if clamped > 0.15 { return Color(red: 1.0, green: 0.68, blue: 0.15) }
        return Color(red: 1.0, green: 0.33, blue: 0.28)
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

            Text("\(pct)%")
                .font(.system(size: fontSize, weight: .semibold).monospacedDigit())
                .foregroundColor(textColor)
                .minimumScaleFactor(0.8)
                .lineLimit(1)
        }
        .frame(width: size, height: size)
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

    private var isLive: Bool {
        store.snapshot.isRecentlyActive
    }

    private func resetText(cycleEnd: Date?, periodLabel: String) -> String {
        if let end = cycleEnd, end > Date() {
            let cd = UsageFormatter.formatCompactCountdown(until: end)
            return "刷新 \(cd)/\(periodLabel)"
        }
        return "满额 · \(periodLabel)"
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
                        Text("24h \(UsageFormatter.formatTokens(store.snapshot.last24hTotalTokens)) · \(store.snapshot.last24hCalls) 轮")
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundColor(.white.opacity(0.78))
                    }
                }

                // Group 1: Gemini Models (Left 5h Ring | Right 7d Ring)
                desktopGroupSection(
                    title: "Gemini Models",
                    stats5h: store.snapshot.gemini5h,
                    stats7d: store.snapshot.gemini7d,
                    rem5h: store.gemini5hRemaining,
                    rem7d: store.gemini7dRemaining
                )

                Divider()
                    .background(Color.white.opacity(0.16))

                // Group 2: Claude & GPT (Left 5h Ring | Right 7d Ring)
                desktopGroupSection(
                    title: "Claude & GPT",
                    stats5h: store.snapshot.claude5h,
                    stats7d: store.snapshot.claude7d,
                    rem5h: store.claude5hRemaining,
                    rem7d: store.claude7dRemaining
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
        }
        .frame(width: 340, height: 194)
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
    private func desktopGroupSection(
        title: String,
        stats5h: GroupWindowStats,
        stats7d: GroupWindowStats,
        rem5h: Double,
        rem7d: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)

            HStack(spacing: 10) {
                desktopRingCell(
                    label: "5h 余量",
                    resetLabel: resetText(cycleEnd: stats5h.cycleEnd, periodLabel: "5h"),
                    remainingFraction: rem5h
                )
                desktopRingCell(
                    label: "7d 余量",
                    resetLabel: resetText(cycleEnd: stats7d.cycleEnd, periodLabel: "7d"),
                    remainingFraction: rem7d
                )
            }
        }
    }

    @ViewBuilder
    private func desktopRingCell(label: String, resetLabel: String, remainingFraction: Double) -> some View {
        HStack(spacing: 8) {
            QuotaRingView(
                fraction: remainingFraction,
                size: 38,
                lineWidth: 3.6,
                trackColor: Color.white.opacity(0.20),
                textColor: .white,
                fontSize: 10.5
            )

            VStack(alignment: .leading, spacing: 2.5) {
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.94))
                Text(resetLabel)
                    .font(.system(size: 10, weight: .regular).monospacedDigit())
                    .foregroundColor(.white.opacity(0.74))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
