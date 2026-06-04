import Combine
import Foundation

/// Owns the break lifecycle: shows the overlay across all displays, runs the
/// countdown, then dismisses and resets the usage tracker.
final class BreakController: ObservableObject {
    /// Seconds left in the current break (drives the on-screen countdown).
    @Published private(set) var remainingSeconds: Int = 0
    @Published private(set) var isBreakActive = false

    let settings: SettingsStore
    private let overlay: OverlayWindowManager
    private let onStart: () -> Void
    private let onFinish: () -> Void
    private var timer: Timer?

    init(settings: SettingsStore,
         overlay: OverlayWindowManager,
         onStart: @escaping () -> Void,
         onFinish: @escaping () -> Void) {
        self.settings = settings
        self.overlay = overlay
        self.onStart = onStart
        self.onFinish = onFinish
    }

    func startBreak() {
        guard !isBreakActive else { return }
        isBreakActive = true
        remainingSeconds = max(1, Int(settings.breakDurationMinutes * 60))
        onStart()
        overlay.show(controller: self)

        let t = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Allowed only in soft enforcement mode.
    func skip() {
        guard settings.enforcementMode == .soft else { return }
        finish()
    }

    private func tick() {
        remainingSeconds -= 1
        if remainingSeconds <= 0 { finish() }
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        guard isBreakActive else { return }
        isBreakActive = false
        overlay.hide()
        onFinish()
    }
}
