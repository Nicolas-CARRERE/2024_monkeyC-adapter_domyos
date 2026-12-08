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
                }

                Section("Zwift") {
                    Toggle(
                        "Auto incline from terrain",
                        isOn: Binding(
                            get: { model.snapshot.autoIncline },
                            set: { model.setAutoIncline($0) }
                        )
                    )
                    Toggle("Allow Zwift speed commands", isOn: bind(\.allowZwiftSpeed))
                    Toggle("KICKR RUN mode (incline control)", isOn: bind(\.kickrRunMode))
                    Text(
                        "Advertise as KICKR RUN so Zwift enables the Controllable/incline tile. Forget and re-pair the device in Zwift after changing this."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    Text("Zwift Run only sends incline. Speed stays under app or console control.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Cadence") {
                    Stepper(value: bind(\.strideMeters), in: 0.5...1.5, step: 0.01) {
                        LabeledContent(
                            "Stride estimate",
                            value: String(format: "%.2f m", model.settings.strideMeters)
                        )
                    }
                    Text("Used only when no watch cadence source is available.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Status") {
                    LabeledContent("Treadmill", value: model.snapshot.treadmillConnected ? "Connected" : "Disconnected")
                    LabeledContent("Zwift", value: model.snapshot.zwiftSubscribed ? "Subscribed" : "Waiting")
                    LabeledContent("Heart rate source", value: model.snapshot.heartRateSource ?? "None")
                    LabeledContent("Cadence source", value: model.snapshot.cadenceSource ?? "None")
                    LabeledContent(
                        "Zwift speed",
                        value: model.snapshot.zwiftSpeedSubscribed ? "Subscribed" : "Not paired"
                    )
                    LabeledContent(
                        "Zwift cadence",
                        value: model.snapshot.zwiftCadenceSubscribed ? "Subscribed" : "Not paired"
                    )
                    LabeledContent(
                        "Zwift control",
                        value: model.snapshot.zwiftControlSubscribed ? "Subscribed" : "Not paired"
                    )
                    LabeledContent("RSC notify", value: rscNotifyText)
                    Button("Pair sensors") {
                        model.showSensorSheet = true
                    }
                }

                Section("Diagnostics") {
                    Toggle("Test cadence (160 spm)", isOn: bind(\.testCadence))
                    Picker("RSC format", selection: bind(\.rscFormat)) {
                        Text("Distance only").tag(RSCFormat.distanceOnly)
                        Text("Stride + running").tag(RSCFormat.strideRunning)
                        Text("Minimal").tag(RSCFormat.minimal)
                    }
                    Text(
                        "Format du paquet RSC envoyé à Zwift. À changer pendant la course pour trouver celui qui affiche la cadence."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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

    private var rscNotifyText: String {
        switch model.snapshot.rscNotifyOK {
        case .some(true): "OK"
        case .some(false): "Queue full"
        case .none: "No data"
        }
    }
}
