import SwiftUI

struct LogView: View {
    @EnvironmentObject private var model: BridgeViewModel
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(displayLogs.enumerated()), id: \.offset) { _, entry in
                    HStack(alignment: .top, spacing: 8) {
                        Text(entry.message)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                        Spacer(minLength: 4)
                        if entry.count > 1 {
                            Text("×\(entry.count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Filter logs")
            .navigationTitle("Log")
            .toolbar {
                Button("Clear") {
                    model.clearLogs()
                }
            }
        }
    }

    private var displayLogs: [(message: String, count: Int)] {
        var collapsed: [(String, Int)] = []
        for line in model.logs where query.isEmpty || line.localizedCaseInsensitiveContains(query) {
            if let last = collapsed.last, last.0 == line {
                collapsed[collapsed.count - 1].1 += 1
            } else {
                collapsed.append((line, 1))
            }
        }
        return collapsed.reversed()
    }
}
