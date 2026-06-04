import Combine
import Foundation
import ServiceManagement

/// The companion animal the user picks.
enum Animal: String, CaseIterable, Identifiable {
    case cat, dog
    var id: String { rawValue }
    var displayName: String { self == .cat ? "Cat" : "Dog" }
    var sfSymbol: String { self == .cat ? "cat.fill" : "dog.fill" }
}

/// How firmly a break is enforced.
/// - soft: a "Skip break" button is shown.
/// - strict: no skip button; the overlay only dismisses when the timer ends.
///   (A full kiosk lock that blocks Cmd-Tab / force-quit is a future version.)
enum EnforcementMode: String, CaseIterable, Identifiable {
    case soft, strict
    var id: String { rawValue }
    var displayName: String { self == .soft ? "Soft — skippable" : "Strict — no skip" }
}

/// Single source of truth for user preferences, persisted in UserDefaults.
final class SettingsStore: ObservableObject {
    private let d = UserDefaults.standard

    private enum K {
        static let animal = "selectedAnimal"
        static let limit = "sessionLimitMinutes"
        static let breakDur = "breakDurationMinutes"
        static let idle = "breakIdleThresholdMinutes"
        static let mode = "enforcementMode"
        static let launch = "launchAtLogin"
    }

    @Published var selectedAnimal: Animal {
        didSet { d.set(selectedAnimal.rawValue, forKey: K.animal) }
    }
    @Published var sessionLimitMinutes: Double {
        didSet { d.set(sessionLimitMinutes, forKey: K.limit) }
    }
    @Published var breakDurationMinutes: Double {
        didSet { d.set(breakDurationMinutes, forKey: K.breakDur) }
    }
    @Published var breakIdleThresholdMinutes: Double {
        didSet { d.set(breakIdleThresholdMinutes, forKey: K.idle) }
    }
    @Published var enforcementMode: EnforcementMode {
        didSet { d.set(enforcementMode.rawValue, forKey: K.mode) }
    }
    @Published var launchAtLogin: Bool {
        didSet {
            d.set(launchAtLogin, forKey: K.launch)
            applyLaunchAtLogin()
        }
    }

    init() {
        d.register(defaults: [
            K.animal: Animal.cat.rawValue,
            K.limit: 180.0,
            K.breakDur: 5.0,
            K.idle: 5.0,
            K.mode: EnforcementMode.soft.rawValue,
            K.launch: false,
        ])
        // didSet does not fire during init, so no accidental writes here.
        selectedAnimal = Animal(rawValue: d.string(forKey: K.animal) ?? "cat") ?? .cat
        sessionLimitMinutes = d.double(forKey: K.limit)
        breakDurationMinutes = d.double(forKey: K.breakDur)
        breakIdleThresholdMinutes = d.double(forKey: K.idle)
        enforcementMode = EnforcementMode(rawValue: d.string(forKey: K.mode) ?? "soft") ?? .soft
        launchAtLogin = d.bool(forKey: K.launch)
    }

    private func applyLaunchAtLogin() {
        do {
            if launchAtLogin {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            NSLog("CoolDown: launch-at-login change failed: \(error.localizedDescription)")
        }
    }
}
