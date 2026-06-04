import Combine
import CoreGraphics
import Foundation

/// Accumulates *active* (non-idle) usage time and fires when the configured
/// session limit is reached. If the user goes idle past the break threshold,
/// the session counter resets automatically (they took a break on their own).
final class UsageTracker: ObservableObject {
    /// Continuous active seconds in the current session. Drives the menu UI.
    @Published private(set) var activeSeconds: TimeInterval = 0

    /// Called on the main thread when `activeSeconds` crosses the session limit.
    var onSessionLimitReached: (() -> Void)?

    private let settings: SettingsStore
    private var timer: Timer?
    private var lastTick: Date?
    private var paused = false

    /// idle-since-any-input. `~0` is kCGAnyInputEventType; CGEventType bridges
    /// as a RawRepresentable so this value is valid (verified at build time).
    private let anyInputEvent = CGEventType(rawValue: ~UInt32(0))!

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func start() {
        let t = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        lastTick = Date()
    }

    /// Reset the session counter (called after a break completes).
    func reset() {
        activeSeconds = 0
        lastTick = Date()
    }

    /// Stop counting (e.g. while a break overlay is showing).
    func pause() { paused = true }

    /// Resume counting from now (without crediting the paused interval).
    func resume() {
        paused = false
        lastTick = Date()
    }

    private func systemIdleSeconds() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInputEvent)
    }

    private func tick() {
        guard !paused else { return }

        let now = Date()
        let elapsed = now.timeIntervalSince(lastTick ?? now)
        lastTick = now

        let idleThreshold = settings.breakIdleThresholdMinutes * 60
        if systemIdleSeconds() >= idleThreshold {
            // User stepped away long enough to count as a break.
            if activeSeconds != 0 { activeSeconds = 0 }
            return
        }

        activeSeconds += elapsed
        if activeSeconds >= settings.sessionLimitMinutes * 60 {
            onSessionLimitReached?()
        }
    }
}
