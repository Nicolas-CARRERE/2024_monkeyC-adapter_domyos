import SwiftUI

struct LogView: View {
    @EnvironmentObject private var model: BridgeViewModel

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.logs.indices.reversed(), id: \.self) { index in
                    Text(model.logs[index])
                        .font(.system(.caption, design: .monospaced))
                }
            }
            .navigationTitle("Log")
            .toolbar {
                Button("Clear") {
                    model.clearLogs()
                }
            }
        }
    }
}
