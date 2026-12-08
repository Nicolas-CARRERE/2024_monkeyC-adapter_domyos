import DomyosBridgeKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: BridgeViewModel

    var body: some View {
        NavigationStack {
            Form {
                Section("Treadmill limits") {
                    Stepper(value: bind(\.maxSpeedKmh), in: 8...20, step: 1) {
                        LabeledContent("Max speed", value: String(format: "%.0f km/h", model.settings.maxSpeedKmh))
                    }
                    Stepper(value: bind(\.maxInclinePercent), in: 5...15, step: 0.5) {
                        LabeledContent(
                            "Max incline",
                            value: String(format: "%.1f %%", model.settings.maxInclinePercent)
                        )
                    }
                    Stepper(value: bind(\.minInclinePercent), in: 0...5, step: 0.5) {
                        LabeledContent(
                            "Min incline",
                            value: String(format: "%.1f %%", model.settings.minInclinePercent)
                        )
                    }
                    Picker("Incline step", selection: bind(\.inclineStepPercent)) {
                        Text("0.5 %").tag(0.5)
                        Text("1.0 %").tag(1.0)
                    }
                    Text("Incline is set manually from the dashboard; Zwift terrain does not drive it.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Status") {
                    LabeledContent("Treadmill", value: model.snapshot.treadmillConnected ? "Connected" : "Disconnected")
                    LabeledContent("Zwift", value: model.snapshot.zwiftSubscribed ? "Subscribed" : "Waiting")
                    LabeledContent("Heart rate source", value: model.snapshot.heartRateSource ?? "None")
                    LabeledContent(
                        "Zwift speed",
                        value: model.snapshot.zwiftSpeedSubscribed ? "Subscribed" : "Not paired"
                    )
                    LabeledContent(
                        "Zwift cardio",
                        value: model.snapshot.zwiftHRSubscribed ? "Subscribed" : "Not paired"
                    )
                    Button("Pair sensors") {
                        model.showSensorSheet = true
                    }
                }

                Section("Bridge") {
                    Button("Stop bridge and belt", role: .destructive) {
                        model.shutdown()
                    }
                    Text(
                        "Keep this app in the foreground during a workout. iOS limits BLE advertising in the background."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $model.showSensorSheet) {
                SensorPairingView()
                    .environmentObject(model)
            }
        }
    }

    private func bind<T>(_ keyPath: WritableKeyPath<BridgeSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: {
                model.settings[keyPath: keyPath] = $0
                model.applySettings()
            }
        )
    }
}
