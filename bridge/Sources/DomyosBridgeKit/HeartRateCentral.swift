import CoreBluetooth
import Foundation

/// Connects to a BLE heart-rate source and, when the source is a Garmin watch
/// in Virtual Run, also reads its RSC cadence. A chest strap only provides HR;
/// in that case cadence falls back to the treadmill estimate.
public final class HeartRateCentral: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var hrMeasurement: CBCharacteristic?
    private var cadenceMeasurement: CBCharacteristic?
    private var reconnectTimer: Timer?
    private var selectionTimer: Timer?
    private var fallback: (peripheral: CBPeripheral, name: String)?
    private var sourceName: String?
    private var isStopping = false
    private let preferredName: String?

    public var onHeartRate: ((UInt8) -> Void)?
    public var onCadence: ((UInt8) -> Void)?
    public var onSourceChanged: ((String?) -> Void)?
    public var onLog: (String) -> Void = { _ in }

    public init(preferredName: String? = nil) {
        self.preferredName = preferredName
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    public func start() {
        isStopping = false
        if central.state == .poweredOn {
            scan()
        }
    }

    public func stop() {
        isStopping = true
        selectionTimer?.invalidate()
        selectionTimer = nil
        reconnectTimer?.invalidate()
        reconnectTimer = nil
        central.stopScan()
        if let peripheral {
            central.cancelPeripheralConnection(peripheral)
        }
        resetConnection()
        onSourceChanged?(nil)
    }

    public var isConnected: Bool {
        peripheral != nil && (hrMeasurement != nil || cadenceMeasurement != nil)
    }

    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        log("SENSOR CENTRAL STATE \(central.state.rawValue)")
        guard central.state == .poweredOn, !isStopping else { return }
        scan()
    }

    private func scan() {
        guard peripheral == nil, !isStopping else { return }
        fallback = nil
        log("SENSOR SCAN")
        central.scanForPeripherals(
            withServices: [CBUUID(string: "180D"), CBUUID(string: "1814")],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        selectionTimer?.invalidate()
        selectionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            guard let self, self.peripheral == nil, let fallback = self.fallback else { return }
            self.connect(fallback.peripheral, name: fallback.name)
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi rssiValue: NSNumber
    ) {
        guard self.peripheral == nil else { return }
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? "Sensor"
        let services = ((advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? [])
            .map { $0.uuidString.uppercased() }
        let hasCadence = services.contains("1814")

        if let preferredName, name.localizedCaseInsensitiveContains(preferredName) {
            log("SENSOR FOUND preferred \(name) rssi=\(rssiValue)")
            connect(peripheral, name: name)
            return
        }
        if hasCadence {
            log("SENSOR FOUND watch \(name) rssi=\(rssiValue)")
            connect(peripheral, name: name)
            return
        }
        if fallback == nil {
            fallback = (peripheral, name)
        }
    }

    private func connect(_ peripheral: CBPeripheral, name: String) {
        selectionTimer?.invalidate()
        selectionTimer = nil
        self.peripheral = peripheral
        sourceName = name
        peripheral.delegate = self
        central.stopScan()
        log("SENSOR CONNECTING \(name)")
        central.connect(peripheral, options: nil)
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        log("SENSOR CONNECTED \(peripheral.name ?? sourceName ?? "?")")
        peripheral.discoverServices([CBUUID(string: "180D"), CBUUID(string: "1814")])
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        log("SENSOR CONNECT FAILED \(String(describing: error))")
        resetConnection()
        if !isStopping {
            scheduleReconnect()
        }
    }

    public func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?
    ) {
        log("SENSOR DISCONNECTED \(String(describing: error))")
        resetConnection()
        onSourceChanged?(nil)
        if !isStopping {
            scheduleReconnect()
        }
    }

    private func resetConnection() {
        peripheral = nil
        hrMeasurement = nil
        cadenceMeasurement = nil
        sourceName = nil
        fallback = nil
    }

    private func scheduleReconnect() {
        guard !isStopping else { return }
        reconnectTimer?.invalidate()
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            self?.reconnectTimer = nil
            self?.scan()
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            log("SENSOR SERVICE ERROR \(error)")
            return
        }
        for service in peripheral.services ?? [] {
            switch service.uuid.uuidString.uppercased() {
            case "180D":
                peripheral.discoverCharacteristics([CBUUID(string: "2A37")], for: service)
            case "1814":
                peripheral.discoverCharacteristics([CBUUID(string: "2A53")], for: service)
            default:
                break
            }
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        if let error {
            log("SENSOR CHARACTERISTIC ERROR \(error)")
            return
        }
        for characteristic in service.characteristics ?? [] {
            switch characteristic.uuid.uuidString.uppercased() {
            case "2A37":
                hrMeasurement = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            case "2A53":
                cadenceMeasurement = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            default:
                break
            }
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            log("SENSOR NOTIFY ERROR \(error)")
            return
        }
        guard characteristic.isNotifying else { return }
        log("SENSOR NOTIFICATIONS ON \(sourceName ?? "")")
        onSourceChanged?(sourceName)
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            log("SENSOR VALUE ERROR \(error)")
            return
        }
        guard let data = characteristic.value else { return }
        switch characteristic.uuid.uuidString.uppercased() {
        case "2A37":
            if let hr = Self.parseHeartRate(data) {
                onHeartRate?(hr)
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

    private func log(_ message: String) {
        onLog(message)
    }
}
