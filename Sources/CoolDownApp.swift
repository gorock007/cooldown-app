import AppKit
import SwiftUI

@main
struct CoolDownApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environmentObject(model)
                .environmentObject(model.tracker)
        } label: {
            Image(systemName: "pawprint.circle.fill")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(model.settings)
        }
    }
}

/// Contents of the menu-bar dropdown.
struct MenuContent: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var tracker: UsageTracker

    var body: some View {
        Text("This session: \(sessionLabel)")

        Button("Take a break now") {
            model.triggerBreakNow()
        }

        Divider()

        SettingsLink {
            Text("Settings…")
        }

        Button("Quit CoolDown") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    private var sessionLabel: String {
        let totalMinutes = Int(tracker.activeSeconds) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }
}
