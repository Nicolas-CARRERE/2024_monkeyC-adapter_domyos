import DomyosBridgeKit
import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var model: BridgeViewModel

    private var metrics: BridgeMetrics { model.snapshot.metrics }
    private var snapshot: BridgeSnapshot { model.snapshot }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 0) {
                        Text(String(format: "%.1f", metrics.speedKmh))
                            .font(.system(size: 88, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("km/h")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 24)

                    HStack(spacing: 12) {
                        metricCard("Incline", String(format: "%.1f %%", metrics.inclinePercent), "mountain.2")
                        metricCard("Heart rate", heartRateText, "heart")
                        metricCard(
                            "Cadence",
                            cadenceText,
                            "figure.run",
                            subtitle: snapshot.cadenceMeasured ? "montre" : "estimation"
                        )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            statusChip("Treadmill", connected: snapshot.treadmillConnected)
                            statusChip("Zwift", connected: snapshot.zwiftSubscribed)
                            Spacer()
                        }
                        HStack {
                            statusChip("HR", connected: snapshot.heartRateSource != nil)
                            statusChip("Cadence", connected: snapshot.cadenceSource != nil)
                            Spacer()
                        }
                        if let source = snapshot.heartRateSource {
                            Text("HR: \(source)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        if let source = snapshot.cadenceSource {
                            Text("Cadence: \(source)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Text(
                            "Zwift : vitesse \(snapshot.zwiftSpeedSubscribed ? "OK" : "—") · cadence \(snapshot.zwiftCadenceSubscribed ? "OK" : "—") · cardio \(snapshot.zwiftHRSubscribed ? "OK" : "—") · contrôle \(snapshot.zwiftControlSubscribed ? "OK" : "—")"
                        )
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if snapshot.heartRateSource == nil || snapshot.cadenceSource == nil {
                        Button {
                            model.showSensorSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "antenna.radiowaves.left.and.right")
                                    .font(.title2)
                                    .foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Pair sensors")
                                        .font(.headline)
                                    Text("Heart rate and cadence")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                            .padding(14)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 12) {
                        targetCard("Target speed", String(format: "%.1f km/h", snapshot.targetSpeedKmh))
                        targetCard("Target incline", String(format: "%.1f %%", snapshot.targetInclinePercent))
                    }

                    if snapshot.autoIncline {
                        HStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Zwift")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(requestedInclineText)
                                    .font(.system(.title2, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                            }
                            Image(systemName: "arrow.right")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tapis")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.1f %%", metrics.inclinePercent))
                                    .font(.system(.title2, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                            }
                            Spacer()
                            if let requested = snapshot.requestedInclinePercent,
                                abs(requested - metrics.inclinePercent) > 0.6
                            {
                                Text("rampe / limite")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                            }
                        }
                        .padding(14)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }

                    HStack {
                        Image(systemName: snapshot.autoIncline ? "wand.and.stars" : "hand.raised")
                        Text(snapshot.autoIncline ? "Auto incline from Zwift" : "Manual incline")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                    if let error = snapshot.lastError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
            }
            .navigationTitle("Domyos Bridge")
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

    private var heartRateText: String {
        metrics.heartRate.map { "\($0) bpm" } ?? "--"
    }

    private var cadenceText: String {
        metrics.cadence > 0 ? "\(metrics.cadence) spm" : "--"
    }

    private var requestedInclineText: String {
        snapshot.requestedInclinePercent.map { String(format: "%.1f %%", $0) } ?? "--"
    }

    private func metricCard(
        _ title: String,
        _ value: String,
        _ icon: String,
        subtitle: String? = nil
    ) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.orange)
            Text(value)
                .font(.headline)
                .monospacedDigit()
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func targetCard(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func statusChip(_ title: String, connected: Bool) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(connected ? Color.green : Color.gray.opacity(0.4))
                .frame(width: 8, height: 8)
            Text(title)
                .font(.caption)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.thinMaterial, in: Capsule())
    }
}
