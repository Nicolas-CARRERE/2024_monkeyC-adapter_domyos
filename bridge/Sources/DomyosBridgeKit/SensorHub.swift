import CoreBluetooth
import Foundation

public struct SensorCandidate: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let rssi: Int
    public let hasHeartRate: Bool
    public let hasCadence: Bool

    public init(id: String, name: String, rssi: Int, hasHeartRate: Bool, hasCadence: Bool) {
        self.id = id
        self.name = name
        self.rssi = rssi
        self.hasHeartRate = hasHeartRate
        self.hasCadence = hasCadence
    }
}

/// Scans for BLE heart-rate (`0x180D`) and running-cadence (`0x1814`)
/// sources and keeps the selected devices connected. Heart rate and cadence
/// can come from the same watch or from two different devices.
public final class SensorHub: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private struct Device {
        var peripheral: CBPeripheral
        var name: String
        var rssi: Int
        var hasHeartRate: Bool
        var hasCadence: Bool
        var connected = false
        var connecting = false
        var hrChar: CBCharacteristic?
        var cadenceChar: CBCharacteristic?
    }

    private var central: CBCentralManager!
    private var devices: [String: Device] = [:]
    private var selectedHeartRateID: String?
    private var selectedCadenceID: String?
    private var isStopping = false
    private var reconnectTimer: Timer?
    private var autoSelectionTimer: Timer?

    public var onCandidatesChanged: (([SensorCandidate]) -> Void)?
    public var onHeartRate: ((UInt8) -> Void)?
    public var onCadence: ((UInt8) -> Void)?
    public var onSourceChanged: ((SensorCandidate?, SensorCandidate?) -> Void)?
    public var onLog: (String) -> Void = { _ in }

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    public func start() {
        isStopping = false
        if central.state == .poweredOn {
            scan()
            scheduleAutoSelection()
        }
    }

    public func stop() {
        isStopping = true
        reconnectTimer?.invalidate()
        reconnectTimer = nil
        autoSelectionTimer?.invalidate()
        autoSelectionTimer = nil
        central.stopScan()
        for device in devices.values where device.connected || device.connecting {
            central.cancelPeripheralConnection(device.peripheral)
        }
        devices.removeAll()
        selectedHeartRateID = nil
        selectedCadenceID = nil
        publishCandidates()
        publishSelection()
    }

    public func rescan() {
        guard central.state == .poweredOn, !isStopping else { return }
        central.stopScan()
        scan()
    }

    public func selectHeartRate(_ id: String?) {
        autoSelectionTimer?.invalidate()
        autoSelectionTimer = nil
        selectedHeartRateID = id
        reconcile()
        publishSelection()
    }

    public func selectCadence(_ id: String?) {
        autoSelectionTimer?.invalidate()
        autoSelectionTimer = nil
        selectedCadenceID = id
        reconcile()
        publishSelection()
    }

    public var candidates: [SensorCandidate] {
        devices.values
            .map(candidate)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public var selectedHeartRate: SensorCandidate? {
        selectedHeartRateID.flatMap { id in devices[id].map(candidate) }
    }

    public var selectedCadence: SensorCandidate? {
        selectedCadenceID.flatMap { id in devices[id].map(candidate) }
    }

    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        log("STATE \(central.state.rawValue)")
        guard central.state == .poweredOn, !isStopping else { return }
        scan()
        scheduleAutoSelection()
    }

    private func scan() {
        guard central.state == .poweredOn, !isStopping else { return }
        log("SCAN")
        central.scanForPeripherals(
            withServices: [CBUUID(string: "180D"), CBUUID(string: "1814")],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    private func scheduleAutoSelection() {
        guard selectedHeartRateID == nil, selectedCadenceID == nil else { return }
        autoSelectionTimer?.invalidate()
        autoSelectionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            guard let self, !self.isStopping else { return }
            guard self.selectedHeartRateID == nil, self.selectedCadenceID == nil else { return }
            if let watch = self.devices.values.first(where: { $0.hasHeartRate && $0.hasCadence }) {
                let id = watch.peripheral.identifier.uuidString
                self.selectedHeartRateID = id
                self.selectedCadenceID = id
            } else {
                if self.selectedCadenceID == nil,
                    let cadence = self.devices.values.first(where: { $0.hasCadence })
                {
                    self.selectedCadenceID = cadence.peripheral.identifier.uuidString
                }
                if self.selectedHeartRateID == nil,
                    let heartRate = self.devices.values.first(where: { $0.hasHeartRate })
                {
                    self.selectedHeartRateID = heartRate.peripheral.identifier.uuidString
                }
            }
            self.reconcile()
            self.publishSelection()
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi rssiValue: NSNumber
    ) {
        let id = peripheral.identifier.uuidString
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? "Sensor"
        let services = ((advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? [])
            .map { $0.uuidString.uppercased() }

        var device =
            devices[id]
            ?? Device(
                peripheral: peripheral,
                name: name,
                rssi: rssiValue.intValue,
                hasHeartRate: false,
                hasCadence: false
            )
        device.name = name
        device.rssi = rssiValue.intValue
        device.hasHeartRate = device.hasHeartRate || services.contains("180D")
        device.hasCadence = device.hasCadence || services.contains("1814")
        devices[id] = device
        peripheral.delegate = self
        publishCandidates()

        if selectedHeartRateID == id || selectedCadenceID == id {
            connectIfNeeded(id)
        }
    }

    private func reconcile() {
        let desired = Set([selectedHeartRateID, selectedCadenceID].compactMap { $0 })
        for (id, device) in devices {
            if desired.contains(id) {
                connectIfNeeded(id)
            } else if device.connected || device.connecting {
                central.cancelPeripheralConnection(device.peripheral)
            }
        }
    }

    private func connectIfNeeded(_ id: String) {
        guard var device = devices[id], !device.connected, !device.connecting else { return }
        device.connecting = true
        devices[id] = device
        log("CONNECT \(device.name)")
        central.connect(device.peripheral, options: nil)
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let id = peripheral.identifier.uuidString
        guard var device = devices[id] else { return }
        device.connected = true
        device.connecting = false
        devices[id] = device
        log("CONNECTED \(device.name)")
        peripheral.discoverServices([CBUUID(string: "180D"), CBUUID(string: "1814")])
        publishSelection()
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier.uuidString
        guard var device = devices[id] else { return }
        device.connected = false
        device.connecting = false
        devices[id] = device
        log("CONNECT FAILED \(device.name) \(String(describing: error))")
        if !isStopping {
            scheduleReconnect()
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        let id = peripheral.identifier.uuidString
        guard var device = devices[id] else { return }
        device.connected = false
        device.connecting = false
        device.hrChar = nil
        device.cadenceChar = nil
        devices[id] = device
        log("DISCONNECTED \(device.name) \(String(describing: error))")
        publishSelection()
        if !isStopping {
            scheduleReconnect()
        }
    }

    private func scheduleReconnect() {
        guard !isStopping else { return }
        reconnectTimer?.invalidate()
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            self?.reconnectTimer = nil
            self?.reconcile()
            self?.scan()
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            log("SERVICE ERROR \(error)")
            return
        }
        let id = peripheral.identifier.uuidString
        if var device = devices[id] {
            for service in peripheral.services ?? [] {
                switch service.uuid.uuidString.uppercased() {
                case "180D":
                    device.hasHeartRate = true
                    peripheral.discoverCharacteristics([CBUUID(string: "2A37")], for: service)
                case "1814":
                    device.hasCadence = true
                    peripheral.discoverCharacteristics([CBUUID(string: "2A53")], for: service)
                default:
                    break
                }
            }
            devices[id] = device
            publishCandidates()
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        if let error {
            log("CHARACTERISTIC ERROR \(error)")
            return
        }
        let id = peripheral.identifier.uuidString
        guard var device = devices[id] else { return }
        for characteristic in service.characteristics ?? [] {
            switch characteristic.uuid.uuidString.uppercased() {
            case "2A37":
                device.hrChar = characteristic
                log("CHAR \(device.name) 2A37")
                peripheral.setNotifyValue(true, for: characteristic)
            case "2A53":
                device.cadenceChar = characteristic
                log("CHAR \(device.name) 2A53")
                peripheral.setNotifyValue(true, for: characteristic)
            default:
                break
            }
        }
        devices[id] = device
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            log("NOTIFY ERROR \(error)")
            return
        }
        guard characteristic.isNotifying else { return }
        let id = peripheral.identifier.uuidString
        log("NOTIFICATIONS ON \(devices[id]?.name ?? "?") \(characteristic.uuid)")
        publishSelection()
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            log("VALUE ERROR \(error)")
            return
        }
        guard let data = characteristic.value else { return }
        switch characteristic.uuid.uuidString.uppercased() {
        case "2A37":
            if let heartRate = Self.parseHeartRate(data) {
                onHeartRate?(heartRate)
            }
        case "2A53":
            if let cadence = Self.parseCadence(data) {
                onCadence?(cadence)
            }
        default:
            break
        }
    }

    static func parseHeartRate(_ data: Data) -> UInt8? {
        guard data.count >= 2 else { return nil }
        let flags = data[data.startIndex]
        if flags & 0x01 != 0 {
            guard data.count >= 3 else { return nil }
            let raw = UInt16(data[data.startIndex + 1]) | (UInt16(data[data.startIndex + 2]) << 8)
            return UInt8(min(255, raw))
        }
        return data[data.startIndex + 1]
    }

    static func parseCadence(_ data: Data) -> UInt8? {
        guard data.count >= 4 else { return nil }
        // flags (1), instantaneous speed (2, m/s * 256), cadence (1)
        return data[data.startIndex + 3]
    }

    private func candidate(_ device: Device) -> SensorCandidate {
        SensorCandidate(
            id: device.peripheral.identifier.uuidString,
            name: device.name,
            rssi: device.rssi,
            hasHeartRate: device.hasHeartRate,
            hasCadence: device.hasCadence
        )
    }

    private func publishCandidates() {
        onCandidatesChanged?(candidates)
    }

    private func publishSelection() {
        onSourceChanged?(selectedHeartRate, selectedCadence)
    }

    private func log(_ message: String) {
        onLog(message)
    }
}
