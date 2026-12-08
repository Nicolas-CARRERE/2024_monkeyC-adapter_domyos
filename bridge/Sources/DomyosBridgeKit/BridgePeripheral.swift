import CoreBluetooth
import Foundation

public final class BridgePeripheral: NSObject, CBPeripheralManagerDelegate {
    private var manager: CBPeripheralManager!
    private var treadmillData: CBMutableCharacteristic!
    private var rscData: CBMutableCharacteristic!
    private var heartRateMeasurement: CBMutableCharacteristic!
    private var controlPoint: CBMutableCharacteristic!
    private var advertisingRequested = false
    public private(set) var advertisedName = "DomyosBridge"
    private var timer: Timer?
    private struct LoggedTX: Equatable {
        var speed: Double
        var incline: Double
        var cadence: UInt8
        var heartRate: UInt8?
    }

    private var latest = BridgeMetrics.zero
    private var lastUpdate = Date.distantPast
    private var lastLoggedTX: LoggedTX?
    private let allowControl: Bool

    public var onControl: ((UInt8, Data) -> UInt8)?
    public var onSubscribed: ((Bool) -> Void)?
    public var onCharacteristicSubscription: ((String, Bool) -> Void)?
    public var onRSCNotifyResult: ((Bool) -> Void)?
    public var rscFormat: RSCFormat = .distanceOnly
    /// Advertise and serve the RSC cadence profile. Off by default: the bridge
    /// only exposes treadmill speed (FTMS) and heart rate.
    public var broadcastCadence = false
    public var log: (String) -> Void = { _ in }

    public init(allowControl: Bool) {
        self.allowControl = allowControl
        super.init()
        manager = CBPeripheralManager(delegate: self, queue: nil)
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        advertisingRequested = false
        lastLoggedTX = nil
        rscData = nil
        manager.stopAdvertising()
        manager.removeAllServices()
    }

    public func setBroadcastCadence(_ enabled: Bool) {
        guard broadcastCadence != enabled else { return }
        broadcastCadence = enabled
        rscData = nil
        guard advertisingRequested else { return }
        manager.stopAdvertising()
        manager.removeAllServices()
        advertisingRequested = false
        addServices()
    }

    public func setAdvertisedName(_ name: String) {
        guard advertisedName != name else { return }
        advertisedName = name
        guard advertisingRequested else { return }
        manager.stopAdvertising()
        startAdvertising()
        log("ADVERTISING as \(name)")
    }

    public func update(_ metrics: BridgeMetrics) {
        latest = metrics
        lastUpdate = Date()
    }

    public func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        log("PERIPHERAL STATE \(peripheral.state.rawValue)")
        guard peripheral.state == .poweredOn else { return }
        addServices()
    }

    private func addServices() {
        let ftms = CBMutableService(type: CBUUID(string: "1826"), primary: true)

        let feature = CBMutableCharacteristic(
            type: CBUUID(string: "2ACC"),
            properties: [.read],
            value: FTMSPackets.featureData(),
            permissions: [.readable]
        )
        treadmillData = CBMutableCharacteristic(
            type: CBUUID(string: "2ACD"),
            properties: [.notify],
            value: nil,
            permissions: []
        )
        let speedRange = CBMutableCharacteristic(
            type: CBUUID(string: "2AD4"),
            properties: [.read],
            value: FTMSPackets.speedRangeData(),
            permissions: [.readable]
        )
        let inclineRange = CBMutableCharacteristic(
            type: CBUUID(string: "2AD5"),
            properties: [.read],
            value: FTMSPackets.inclineRangeData(),
            permissions: [.readable]
        )
        controlPoint = CBMutableCharacteristic(
            type: CBUUID(string: "2AD9"),
            properties: [.write, .indicate],
            value: nil,
            permissions: [.writeable]
        )
        ftms.characteristics = [feature, treadmillData, speedRange, inclineRange, controlPoint]

        let rsc = CBMutableService(type: CBUUID(string: "1814"), primary: true)
        if broadcastCadence {
            let rscFeature = CBMutableCharacteristic(
                type: CBUUID(string: "2A54"),
                properties: [.read],
                value: FTMSPackets.rscFeatureData(),
                permissions: [.readable]
            )
            rscData = CBMutableCharacteristic(
                type: CBUUID(string: "2A53"),
                // Notify only. Combining .read with .notify and a non-nil value
                // crashes CoreBluetooth while adding the service (verified on
                // macOS 26); Zwift subscribes, so a readable value is not needed.
                properties: [.notify],
                value: nil,
                permissions: []
            )
            rsc.characteristics = [rscFeature, rscData]
        }

        let heartRate = CBMutableService(type: CBUUID(string: "180D"), primary: true)
        heartRateMeasurement = CBMutableCharacteristic(
            type: CBUUID(string: "2A37"),
            properties: [.notify],
            value: nil,
            permissions: []
        )
        heartRate.characteristics = [heartRateMeasurement]

        manager.add(ftms)
        if broadcastCadence {
            manager.add(rsc)
        }
        manager.add(heartRate)
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            log("ADD ERROR \(service.uuid): \(error)")
            return
        }
        log("ADDED \(service.uuid)")
        guard !advertisingRequested else { return }
        advertisingRequested = true
        startAdvertising()
    }

    private func startAdvertising() {
        var services = [CBUUID(string: "1826"), CBUUID(string: "180D")]
        if broadcastCadence {
            services.append(CBUUID(string: "1814"))
        }
        manager.startAdvertising([
            CBAdvertisementDataLocalNameKey: advertisedName,
            CBAdvertisementDataServiceUUIDsKey: services,
        ])
    }

    public func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error {
            log("ADV ERROR \(error)")
        } else {
            log("ADVERTISING as \(advertisedName)")
        }
    }

    public func peripheralManager(
        _ peripheral: CBPeripheralManager,
        central: CBCentral,
        didSubscribeTo characteristic: CBCharacteristic
    ) {
        log("SUBSCRIBE \(characteristic.uuid) central=\(central.identifier)")
        onCharacteristicSubscription?(characteristic.uuid.uuidString, true)
        onSubscribed?(true)
        startTimerIfNeeded()
    }

    public func peripheralManager(
        _ peripheral: CBPeripheralManager,
        central: CBCentral,
        didUnsubscribeFrom characteristic: CBCharacteristic
    ) {
        log("UNSUBSCRIBE \(characteristic.uuid) central=\(central.identifier)")
        onCharacteristicSubscription?(characteristic.uuid.uuidString, false)
        onSubscribed?(false)
    }

    public func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {}

    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        guard let value = request.characteristic.value else {
            peripheral.respond(to: request, withResult: .success)
            return
        }
        guard request.offset <= value.count else {
            peripheral.respond(to: request, withResult: .invalidOffset)
            return
        }
        request.value = value.subdata(in: request.offset..<value.count)
        peripheral.respond(to: request, withResult: .success)
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            let value = request.value ?? Data()
            log("WRITE \(request.characteristic.uuid) \(hex(value))")
            peripheral.respond(to: request, withResult: .success)

            guard request.characteristic.uuid == CBUUID(string: "2AD9"), let opcode = value.first else {
                continue
            }
            let result: UInt8
            if let onControl {
                result = onControl(opcode, Data(value.dropFirst()))
            } else if allowControl || opcode == 0x00 || opcode == 0x01 {
                result = 0x01
            } else {
                result = 0x02  // opcode not supported in read-only mode
            }
            let response = Data([0x80, opcode, result])
            _ = manager.updateValue(response, for: controlPoint, onSubscribedCentrals: nil)
        }
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        log("FTMS/RSC UPDATE START")
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let fresh = Date().timeIntervalSince(self.lastUpdate) < 2.0
            let metrics = fresh ? self.latest : .zero
            let ftmsOK = self.manager.updateValue(
                FTMSPackets.treadmillData(metrics), for: self.treadmillData, onSubscribedCentrals: nil)
            var rscOK: Bool?
            if self.broadcastCadence, let rscData = self.rscData {
                let packet = FTMSPackets.rscMeasurement(metrics, format: self.rscFormat)
                let ok = self.manager.updateValue(packet, for: rscData, onSubscribedCentrals: nil)
                rscOK = ok
                self.onRSCNotifyResult?(ok)
            }
            _ = self.manager.updateValue(
                Data([0x00, metrics.heartRate ?? 0]), for: self.heartRateMeasurement, onSubscribedCentrals: nil)
            let tx = LoggedTX(
                speed: metrics.speedKmh,
                incline: metrics.inclinePercent,
                cadence: metrics.cadence,
                heartRate: metrics.heartRate
            )
            if ftmsOK || rscOK == true, tx != self.lastLoggedTX {
                self.lastLoggedTX = tx
                self.log(
                    String(
                        format: "TX %.1f km/h %.1f %% hr=%@ ftms=%d rsc=%@", metrics.speedKmh,
                        metrics.inclinePercent, metrics.heartRate.map(String.init) ?? "-",
                        ftmsOK ? 1 : 0, rscOK.map { $0 ? "1" : "0" } ?? "-"))
            }
        }
    }

    private func hex(_ data: Data) -> String {
        data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
