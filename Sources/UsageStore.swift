import Foundation
import Combine

@MainActor
final class UsageStore: ObservableObject {
    static let shared = UsageStore()

    @Published private(set) var snapshot = UsageSnapshot()
    let settings = WidgetSettings.shared

    private let scanner = TranscriptScanner()
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    var onUpdate: (() -> Void)?

    private init() {
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
                self?.onUpdate?()
            }
            .store(in: &cancellables)
    }

    func startPolling() {
        refreshNow()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func refreshNow() {
        scanner.scanAsync { [weak self] snap in
            Task { @MainActor in
                guard let self else { return }
                self.snapshot = snap
                self.onUpdate?()
            }
        }
    }

    var gemini5hRemaining: Double {
        settings.remainingFraction(
            usedEffective: snapshot.gemini5h.effectiveBurnTokens,
            budgetMillions: settings.gemini5hBudgetM
        )
    }

    var gemini7dRemaining: Double {
        settings.remainingFraction(
            usedEffective: snapshot.gemini7d.effectiveBurnTokens,
            budgetMillions: settings.gemini7dBudgetM
        )
    }

    var claude5hRemaining: Double {
        settings.remainingFraction(
            usedEffective: snapshot.claude5h.effectiveBurnTokens,
            budgetMillions: settings.claude5hBudgetM
        )
    }

    var claude7dRemaining: Double {
        settings.remainingFraction(
            usedEffective: snapshot.claude7d.effectiveBurnTokens,
            budgetMillions: settings.claude7dBudgetM
        )
    }

    var lowest5hRemaining: Double {
        min(gemini5hRemaining, claude5hRemaining)
    }

    var activeContextUsed: Double {
        snapshot.activeSession?.contextUsedFraction ?? 0.0
    }
}
