import Combine

/// Wires the pieces together and owns their lifetimes:
/// UsageTracker -> (limit reached) -> BreakController -> OverlayWindowManager.
final class AppModel: ObservableObject {
    let settings: SettingsStore
    let tracker: UsageTracker
    let overlay: OverlayWindowManager
    let breakController: BreakController

    init() {
        let settings = SettingsStore()
        let tracker = UsageTracker(settings: settings)
        let overlay = OverlayWindowManager(settings: settings)

        self.settings = settings
        self.tracker = tracker
        self.overlay = overlay
        self.breakController = BreakController(
            settings: settings,
            overlay: overlay,
            onStart: { tracker.pause() },
            onFinish: {
                tracker.reset()
                tracker.resume()
            }
        )

        tracker.onSessionLimitReached = { [weak self] in
            self?.breakController.startBreak()
        }
        tracker.start()
    }

    /// Manually trigger a break (menu "Take a break now").
    func triggerBreakNow() {
        breakController.startBreak()
    }
}
