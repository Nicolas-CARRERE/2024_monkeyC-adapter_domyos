import CoreBluetooth
import DomyosProtocol
import Foundation

public final class TreadmillCentral: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?
    private var assembler = DomyosFrameAssembler()
    private var writeQueue: [[UInt8]] = []
    private var writeTimer: Timer?
    private var pollTimer: Timer?
    private var reconnectTimer: Timer?
    private var isWriting = false
    private struct LoggedStatus: Equatable {
        var speed: Double
        var incline: Double
        var heartRate: Int?
        var running: Bool
    }

    private var lastStatusAt: Date?
    private var lastLoggedStatus: LoggedStatus?
    private var sessionStart = Date()
    private var distanceMeters: Double = 0
    public var strideMeters: Double = 0.85
    private var targetSpeed: Double
    private var targetIncline: Double
    private let autoStart: Bool
    private var didAutoStart = false
    private var isStopping = false
    private var sessionInitialized = false
    private var lastStopAt = Date.distantPast
    private var latestSpeed = 0.0
    private var pendingStart: DispatchWorkItem?

    public var onMetrics: ((BridgeMetrics) -> Void)?
    public var onLog: (String) -> Void = { _ in }
    public var onConnectionChanged: ((Bool) -> Void)?
    public var onConsoleEvent: ((UInt8) -> Void)?

    public var isConnected: Bool {
        peripheral != nil && writeChar != nil && notifyChar != nil
    }

    public var targetSpeedKmh: Double { targetSpeed }
    public var targetInclinePercent: Double { targetIncline }

    public init(speed: Double, incline: Double, autoStart: Bool) {
        targetSpeed = speed
        targetIncline = incline
        self.autoStart = autoStart
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    public func stopBelt() {
        pendingStart?.cancel()
        pendingStart = nil
        lastStopAt = Date()
        sessionInitialized = false
        enqueue([DomyosCommand.stop])
        log("STOP requested")
    }

    public func disconnect() {
        isStopping = true
        onConnectionChanged?(false)
        cleanup()
        if let peripheral {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    public func setSpeed(_ speedKmh: Double) {
        let clamped = min(18, max(0, speedKmh))
        targetSpeed = clamped
        enqueue([DomyosCommand.forceSpeedIncline(speedKmh: clamped, inclinePercent: targetIncline)])
        log(String(format: "SET speed %.1f km/h", clamped))
    }

    public func setIncline(_ inclinePercent: Double) {
        let clamped = min(10, max(0, inclinePercent))
        targetIncline = clamped
        enqueue([DomyosCommand.forceSpeedIncline(speedKmh: targetSpeed, inclinePercent: clamped)])
        log(String(format: "SET incline %.1f %%", clamped))
    }

    public func setTargets(speedKmh: Double, inclinePercent: Double) {
        let speed = min(18, max(0, speedKmh))
        let incline = min(10, max(0, inclinePercent))
        targetSpeed = speed
        targetIncline = incline
        enqueue([DomyosCommand.forceSpeedIncline(speedKmh: speed, inclinePercent: incline)])
        log(String(format: "SET %.1f km/h %.1f %%", speed, incline))
    }

    public func setDesiredTargets(speedKmh: Double, inclinePercent: Double) {
        targetSpeed = min(18, max(0, speedKmh))
        targetIncline = min(10, max(0, inclinePercent))
    }

    public func handleControl(_ opcode: UInt8, _ payload: Data) {
        switch opcode {
        case 0x02:
            guard payload.count >= 2 else { return }
            let raw = UInt16(payload[payload.startIndex]) | (UInt16(payload[payload.startIndex + 1]) << 8)
            let speed = min(18, max(0, Double(raw) / 100))
            targetSpeed = speed
            enqueue([DomyosCommand.forceSpeedIncline(speedKmh: speed, inclinePercent: targetIncline)])
            log(String(format: "CONTROL speed %.1f km/h", speed))
        case 0x03:
            guard payload.count >= 2 else { return }
            let raw = UInt16(payload[payload.startIndex]) | (UInt16(payload[payload.startIndex + 1]) << 8)
            let incline = min(10, max(0, Double(Int16(bitPattern: raw)) / 10))
            targetIncline = incline
            enqueue([DomyosCommand.forceSpeedIncline(speedKmh: targetSpeed, inclinePercent: incline)])
            log(String(format: "CONTROL incline %.1f %%", incline))
        case 0x07:
            startBelt()
        case 0x08, 0x01:
            stopBelt()
        default:
            log("CONTROL opcode 0x\(String(format: "%02X", opcode)) ignored")
        }
    }

    public func startBelt() {
        guard peripheral != nil, writeChar != nil else {
            log("START ignored: treadmill not connected")
            return
        }

        let delay = max(0, 1.0 - Date().timeIntervalSince(lastStopAt))
        if delay > 0 {
            pendingStart?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.pendingStart = nil
                self?.startBelt()
            }
            pendingStart = item
            log(String(format: "START delayed %.1f s for motor re-arm", delay))
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
            return
        }

        if !sessionInitialized {
            enqueue(DomyosCommand.baseInit)
            sessionInitialized = true
            log("RE-INIT before start")
        }
        enqueue(DomyosCommand.startChunks(speedKmh: targetSpeed, inclinePercent: targetIncline))
        log(String(format: "START requested at %.1f km/h, %.1f %%", targetSpeed, targetIncline))
    }

    private func log(_ message: String) {
        onLog(message)
    }

    // MARK: - CBCentralManagerDelegate

    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        log("CENTRAL STATE \(central.state.rawValue)")
        guard central.state == .poweredOn, !isStopping else { return }
        scan()
    }

    private func scan() {
        guard peripheral == nil, !isStopping else { return }
        log("SCAN for Domyos-...")
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi rssiValue: NSNumber
    ) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
        guard name.hasPrefix("Domyos"), self.peripheral == nil else { return }
        log("FOUND \(name) rssi=\(rssiValue)")
        self.peripheral = peripheral
        peripheral.delegate = self
        central.stopScan()
        central.connect(peripheral, options: nil)
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        log("CONNECTED \(peripheral.name ?? "?")")
        peripheral.discoverServices([CBUUID(string: DomyosUUID.service)])
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        log("CONNECT FAILED \(String(describing: error))")
        onConnectionChanged?(false)
        self.peripheral = nil
        if !isStopping {
            scheduleReconnect()
        }
    }

    public func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?
    ) {
        log("DISCONNECTED \(String(describing: error))")
        onConnectionChanged?(false)
        cleanup()
        if !isStopping {
            scheduleReconnect()
        }
    }

    private func scheduleReconnect() {
        guard !isStopping else { return }
        reconnectTimer?.invalidate()
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            self?.reconnectTimer = nil
            self?.scan()
        }
    }

    // MARK: - CBPeripheralDelegate

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            log("SERVICE ERROR \(error)")
            return
        }
        for service in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(
                [
                    CBUUID(string: DomyosUUID.writeCharacteristic),
                    CBUUID(string: DomyosUUID.notifyCharacteristic),
                ],
                for: service
            )
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?)
    {
        if let error {
            log("CHARACTERISTIC ERROR \(error)")
            return
        }
        for characteristic in service.characteristics ?? [] {
            let uuid = characteristic.uuid.uuidString.uppercased()
            if uuid.hasPrefix("49535343-8841") {
                writeChar = characteristic
            } else if uuid.hasPrefix("49535343-1E4D") {
                notifyChar = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
        if writeChar != nil, notifyChar != nil {
            log("GATT READY")
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?
    ) {
        if let error {
            log("NOTIFY ERROR \(error)")
            return
        }
        guard characteristic.isNotifying else { return }
        log("NOTIFICATIONS ON")
        onConnectionChanged?(true)
        beginSession()
    }

    private func beginSession() {
        assembler.reset()
        distanceMeters = 0
        lastStatusAt = nil
        lastLoggedStatus = nil
        sessionStart = Date()
        lastStopAt = .distantPast
        latestSpeed = 0
        sessionInitialized = true
        enqueue(DomyosCommand.baseInit)
        startPolling()
        if autoStart && !didAutoStart {
            didAutoStart = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
                self?.startBelt()
            }
        }
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.enqueue([DomyosCommand.noOp])
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?
    ) {
        if let error {
            log("NOTIFY VALUE ERROR \(error)")
            return
        }
        guard let data = characteristic.value else { return }
        let frames = assembler.append(Array(data))
        for frame in frames where frame.count == 26 && frame[0] == 0xF0 && frame[1] == 0xBC {
            handleStatusFrame(frame)
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?)
    {
        if let error {
            log("WRITE ERROR \(error)")
        }
    }

    private func handleStatusFrame(_ frame: [UInt8]) {
        do {
            let status = try TreadmillStatus(frame: frame)
            let wasRunning = latestSpeed > 0.1
            latestSpeed = status.speedKmh
            if wasRunning, status.speedKmh < 0.1 {
                // The belt was stopped from the console or by a safety event:
                // the next start must re-run the init sequence.
                sessionInitialized = false
                lastStopAt = Date()
            }
            if frame[22] != 0 {
                onConsoleEvent?(frame[22])
            }
            let now = Date()
            if let lastStatusAt {
                let dt = max(0, now.timeIntervalSince(lastStatusAt))
                distanceMeters += max(0, status.speedKmh / 3.6 * dt)
            }
            lastStatusAt = now

            let cadence: UInt8
            if status.speedKmh > 0.1, strideMeters > 0.1 {
                let stepsPerSecond = status.speedKmh / 3.6 / strideMeters
                cadence = UInt8(min(220, max(0, Int((stepsPerSecond * 60).rounded()))))
            } else {
                cadence = 0
            }

            let metrics = BridgeMetrics(
                speedKmh: status.speedKmh,
                inclinePercent: status.inclinePercent,
                heartRate: status.heartRate.flatMap { UInt8(exactly: $0) },
                elapsedSeconds: UInt16(clamping: Int(Date().timeIntervalSince(sessionStart))),
                distanceMeters: UInt32(min(distanceMeters, Double(UInt32.max))),
                cadence: cadence
            )
            let logged = LoggedStatus(
                speed: status.speedKmh,
                incline: status.inclinePercent,
                heartRate: status.heartRate,
                running: status.speedKmh > 0.1
            )
            if logged != lastLoggedStatus {
                lastLoggedStatus = logged
                log(
                    String(
                        format: "STATUS %.1f km/h %.1f %% hr=%@ elapsed=%us",
                        status.speedKmh,
                        status.inclinePercent,
                        status.heartRate.map(String.init) ?? "-",
                        status.elapsedSeconds
                    )
                )
            }
            onMetrics?(metrics)
        } catch {
            log("STATUS FRAME REJECTED \(error)")
        }
    }

    // MARK: - Write queue

    private func enqueue(_ frames: [[UInt8]]) {
        writeQueue.append(contentsOf: frames)
        pumpWrites()
    }

    private func pumpWrites() {
        guard !isWriting, let peripheral, let writeChar, !writeQueue.isEmpty else { return }
        isWriting = true
        let frame = writeQueue.removeFirst()
        peripheral.writeValue(Data(frame), for: writeChar, type: .withResponse)
        writeTimer?.invalidate()
        writeTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: false) { [weak self] _ in
            self?.isWriting = false
            self?.writeTimer = nil
            self?.pumpWrites()
        }
    }

    private func cleanup() {
        pendingStart?.cancel()
        pendingStart = nil
        pollTimer?.invalidate()
        pollTimer = nil
        writeTimer?.invalidate()
        writeTimer = nil
        isWriting = false
        writeQueue.removeAll()
        assembler.reset()
        sessionInitialized = false
        latestSpeed = 0
        lastLoggedStatus = nil
        peripheral = nil
        writeChar = nil
        notifyChar = nil
        lastStatusAt = nil
    }
}
