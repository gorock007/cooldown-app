import SwiftUI
import SpriteKit

/// The full-screen break overlay: a dimmed backdrop, the realistic companion,
/// a big bold countdown, the break message, and (in soft mode) a Skip button.
/// Text sits on the left so the animal (positioned on the right by the scene)
/// stays visible.
struct BreakOverlayView: View {
    let scene: AnimalScene
    @EnvironmentObject var controller: BreakController
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()

            SpriteView(scene: scene, options: [.allowsTransparency])
                .ignoresSafeArea()
                .allowsHitTesting(false) // let the Skip button receive clicks

            HStack {
                VStack(alignment: .leading, spacing: 10) {
                    Spacer()

                    Text("Time to take a break")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))

                    Text(timeString(controller.remainingSeconds))
                        .font(.system(size: 168, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.4)
                        .lineLimit(1)
                        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)

                    Text("You've been working a while. Stand up, stretch, do some push-ups.")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.8))

                    if settings.enforcementMode == .soft {
                        Button { controller.skip() } label: {
                            Text("Skip break")
                                .font(.headline)
                                .padding(.horizontal, 26)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.white.opacity(0.22))
                        .foregroundStyle(.white)
                        .padding(.top, 14)
                    }

                    Spacer()
                }
                .padding(.leading, 80)

                Spacer()
            }
        }
    }

    private func timeString(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
