import AppKit
import SwiftUI

/// A borderless window that is still allowed to become key, so SwiftUI buttons
/// (e.g. "Skip break") inside the overlay receive clicks even though the app is
/// a menu-bar accessory.
final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Creates one full-screen overlay window per display and tears them down when
/// the break ends. Handles monitors being plugged/unplugged mid-break.
final class OverlayWindowManager {
    private let settings: SettingsStore
    private var windows: [NSWindow] = []
    private weak var controller: BreakController?

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func show(controller: BreakController) {
        self.controller = controller
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        build()
        NSApp.activate(ignoringOtherApps: true)
    }

    func hide() {
        NotificationCenter.default.removeObserver(
            self,
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }

    @objc private func screensChanged() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        build()
    }

    private func build() {
        guard let controller else { return }
        let photo = AnimalImageProvider.shared.texture(for: settings.selectedAnimal)
        for screen in NSScreen.screens {
            let scene = AnimalScene(size: screen.frame.size,
                                    animal: settings.selectedAnimal,
                                    photo: photo)
            let root = BreakOverlayView(scene: scene)
                .environmentObject(controller)
                .environmentObject(settings)

            let window = OverlayWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = false
            window.contentView = NSHostingView(rootView: root)
            window.setFrame(screen.frame, display: true)
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }
    }
}
