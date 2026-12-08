import Combine
import DomyosBridgeKit
import Foundation

final class BridgeViewModel: ObservableObject {
    @Published private(set) var snapshot = BridgeSnapshot()
    @Published var settings = BridgeSettings()
    @Published private(set) var logs: [String] = []

    private let controller: BridgeController

    init() {
        controller = BridgeController(settings: settings)
        controller.onSnapshot = { [weak self] snapshot in
            DispatchQueue.main.async {
                self?.snapshot = snapshot
            }
        }
        controller.onLog = { [weak self] message in
            DispatchQueue.main.async {
                guard let self else { return }
                self.logs.append(message)
                if self.logs.count > 300 {
                    self.logs.removeFirst(self.logs.count - 300)
                }
            }
        }
        controller.start()
    }

    func startBelt() { controller.startBelt() }
    func stopBelt() { controller.stopBelt() }
    func adjustSpeed(by delta: Double) { controller.adjustSpeed(by: delta) }
    func adjustIncline(by delta: Double) { controller.adjustIncline(by: delta) }
    func emergencyStop() { controller.emergencyStop() }
    func shutdown() { controller.stop() }

    func setAutoIncline(_ enabled: Bool) {
        controller.setAutoIncline(enabled)
        settings.autoIncline = enabled
    }

    func applySettings() {
        settings.autoIncline = snapshot.autoIncline
        controller.updateSettings(settings)
    }

    func clearLogs() {
        logs.removeAll()
    }
}
