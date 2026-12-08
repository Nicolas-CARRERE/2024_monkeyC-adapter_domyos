import DomyosBridgeKit
import SwiftUI

struct SensorPairingView: View {
    @EnvironmentObject private var model: BridgeViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    noneRow(selected: model.selectedHeartRate == nil) {
                        model.selectHeartRate(nil)
                    }
                    ForEach(heartRateCandidates) { candidate in
                        sensorRow(
                            candidate,
                            selected: model.selectedHeartRate?.id == candidate.id
                        ) {
                            model.selectHeartRate(candidate.id)
                        }
                    }
                } header: {
                    Text("Heart rate")
                } footer: {
                    Text("Choose a BLE chest strap or a Garmin watch in Broadcast HR / Virtual Run.")
                }

                Section {
                    noneRow(selected: model.selectedCadence == nil) {
                        model.selectCadence(nil)
                    }
                    ForEach(cadenceCandidates) { candidate in
                        sensorRow(
                            candidate,
                            selected: model.selectedCadence?.id == candidate.id
                        ) {
                            model.selectCadence(candidate.id)
                        }
                    }
                } header: {
                    Text("Cadence")
                } footer: {
                    Text(
                        "Select the watch here too (not only under Heart rate). For watch cadence, start Virtual Run, then Rescan."
                    )
                }

                Section {
                    Button {
                        model.rescanSensors()
                    } label: {
                        Label("Rescan", systemImage: "arrow.clockwise")
                    }
                    if model.sensorCandidates.isEmpty {
                        Text("No sensors found. Start Broadcast HR or Virtual Run on the watch, then rescan.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Sensors")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var heartRateCandidates: [SensorCandidate] {
        model.sensorCandidates.filter(\.hasHeartRate)
    }

    private var cadenceCandidates: [SensorCandidate] {
        model.sensorCandidates.filter(\.hasCadence)
    }

    private func noneRow(selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: "xmark.circle")
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                Text("None")
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
            .contentShape(Rectangle())
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    private func sensorRow(
        _ candidate: SensorCandidate,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: candidate.hasCadence ? "applewatch" : "heart")
                    .foregroundStyle(.orange)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.name)
                        .foregroundStyle(.primary)
                    HStack(spacing: 6) {
                        if candidate.hasHeartRate { badge("HR") }
                        if candidate.hasCadence { badge("CAD") }
                        Text("\(candidate.rssi) dBm")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
            .contentShape(Rectangle())
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.orange.opacity(0.15), in: Capsule())
            .foregroundStyle(.orange)
    }
}
