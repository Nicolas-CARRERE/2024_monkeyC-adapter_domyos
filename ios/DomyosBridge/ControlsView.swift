import SwiftUI

struct ControlsView: View {
    @EnvironmentObject private var model: BridgeViewModel

    private var connected: Bool { model.snapshot.treadmillConnected }
    private var running: Bool { model.snapshot.metrics.speedKmh > 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HStack(spacing: 12) {
                        Button {
                            model.startBelt()
                        } label: {
                            Label("Start", systemImage: "play.fill")
                                .font(.title3.bold())
                                .frame(maxWidth: .infinity, minHeight: 64)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                        .disabled(!connected || running)

                        Button {
                            model.stopBelt()
                        } label: {
                            Label("Stop", systemImage: "stop.fill")
                                .font(.title3.bold())
                                .frame(maxWidth: .infinity, minHeight: 64)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(!connected || !running)
                    }

                    controlCard(
                        title: "Speed",
                        value: String(format: "%.1f km/h", model.snapshot.targetSpeedKmh),
                        minus: { model.adjustSpeed(by: -0.5) },
                        plus: { model.adjustSpeed(by: 0.5) },
                        enabled: connected
                    )

                    controlCard(
                        title: "Incline",
                        value: String(format: "%.1f %%", model.snapshot.targetInclinePercent),
                        minus: { model.adjustIncline(by: -0.5) },
                        plus: { model.adjustIncline(by: 0.5) },
                        enabled: connected
                    )

                    Toggle(
                        "Auto incline from Zwift",
                        isOn: Binding(
                            get: { model.snapshot.autoIncline },
                            set: { model.setAutoIncline($0) }
                        )
                    )
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))

                    Button(role: .destructive) {
                        model.emergencyStop()
                    } label: {
                        Label("Emergency stop", systemImage: "exclamationmark.octagon.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)

                    if !connected {
                        Text("Treadmill not connected. The bridge is scanning for a Domyos-... console.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
            }
            .navigationTitle("Controls")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.showSensorSheet = true
                    } label: {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                    }
                    .accessibilityLabel("Pair sensors")
                }
            }
            .sheet(isPresented: $model.showSensorSheet) {
                SensorPairingView()
                    .environmentObject(model)
            }
        }
    }

    private func controlCard(
        title: String,
        value: String,
        minus: @escaping () -> Void,
        plus: @escaping () -> Void,
        enabled: Bool
    ) -> some View {
        VStack(spacing: 14) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                Text(value)
                    .font(.title3)
                    .monospacedDigit()
            }
            HStack(spacing: 16) {
                Button(action: minus) {
                    Image(systemName: "minus")
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                .disabled(!enabled)

                Button(action: plus) {
                    Image(systemName: "plus")
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                .disabled(!enabled)
            }
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
