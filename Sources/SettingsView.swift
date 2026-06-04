import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Companion") {
                Picker("Animal", selection: $settings.selectedAnimal) {
                    ForEach(Animal.allCases) { animal in
                        Label(animal.displayName, systemImage: animal.sfSymbol)
                            .tag(animal)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Timing") {
                sliderRow("Work session", value: $settings.sessionLimitMinutes,
                          range: 5...300, step: 5)
                sliderRow("Break length", value: $settings.breakDurationMinutes,
                          range: 1...30, step: 1)
                sliderRow("Idle counts as a break after", value: $settings.breakIdleThresholdMinutes,
                          range: 1...30, step: 1)
            }

            Section("Enforcement") {
                Picker("Mode", selection: $settings.enforcementMode) {
                    ForEach(EnforcementMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Text("Strict hides the Skip button. A full screen-lock (blocking Cmd-Tab and force-quit) is planned for a later version.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Launch at login", isOn: $settings.launchAtLogin)
            }
        }
        .formStyle(.grouped)
        .frame(width: 400, height: 430)
    }

    @ViewBuilder
    private func sliderRow(_ title: String, value: Binding<Double>,
                           range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value.wrappedValue)) min")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: step)
        }
    }
}
