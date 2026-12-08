import Foundation

public struct BridgeSettings: Equatable, Sendable {
    public var maxSpeedKmh: Double = 16
    public var maxInclinePercent: Double = 10
    public var minInclinePercent: Double = 0
    public var inclineStepPercent: Double = 0.5
    public var inclineRateLimitSeconds: Double = 2
    public var autoIncline: Bool = false
    public var allowZwiftSpeed: Bool = false
    public var strideMeters: Double = 0.85
    public var targetSpeedKmh: Double = 4
    public var targetInclinePercent: Double = 0
    public var testCadence = false
    public var kickrRunMode = false
    public var rscFormat: RSCFormat = .distanceOnly
    public var broadcastCadence = false

    public init() {}
}

public struct BridgeSnapshot: Equatable, Sendable {
    public var metrics = BridgeMetrics.zero
    public var treadmillConnected = false
    public var zwiftSubscribed = false
    public var autoIncline = true
    public var targetSpeedKmh = 4.0
    public var targetInclinePercent = 0.0
    public var heartRateSource: String?
    public var cadenceSource: String?
    public var cadenceMeasured = false
    public var requestedInclinePercent: Double?
    public var zwiftSpeedSubscribed = false
    public var zwiftCadenceSubscribed = false
    public var zwiftHRSubscribed = false
    public var zwiftControlSubscribed = false
    public var rscNotifyOK: Bool?
    public var lastError: String?

    public init() {}
}

public final class BridgeController {
    public var onSnapshot: ((BridgeSnapshot) -> Void)?
    public var onLog: ((String) -> Void)?
    public var onSensorCandidates: (([SensorCandidate]) -> Void)?
    public var onSensorSelection: ((SensorCandidate?, SensorCandidate?) -> Void)?

    private let peripheral: BridgePeripheral
    private let treadmill: TreadmillCentral
    private let sensors: SensorHub
    private var settings: BridgeSettings
    private var inclinePolicy: InclinePolicy
    private var snapshot = BridgeSnapshot()
    private var latestMetrics = BridgeMetrics.zero
    private var currentHeartRate: UInt8?
    private var currentCadence: UInt8?
    private var lastCadenceAt = Date.distantPast
    private var lastLoggedCadence: UInt8?
    private var lastZwiftStatusLog: String?
    private var lastInclineCommandAt = Date.distantPast
    private var lastCommandAt = Date.distantPast
    private var pendingIncline: Double?
    private var pendingInclineFromZwift = false
    private var inclineWorkItem: DispatchWorkItem?
    private var started = false

    public init(settings: BridgeSettings = BridgeSettings(), allowControl: Bool = true) {
        self.settings = settings
        inclinePolicy = InclinePolicy(
            minPercent: settings.minInclinePercent,
            maxPercent: settings.maxInclinePercent,
            stepPercent: settings.inclineStepPercent
        )
        peripheral = BridgePeripheral(allowControl: allowControl)
        treadmill = TreadmillCentral(
            speed: settings.targetSpeedKmh,
            incline: settings.targetInclinePercent,
            autoStart: false
        )
        sensors = SensorHub()
        treadmill.strideMeters = settings.strideMeters
        peripheral.rscFormat = settings.rscFormat
        peripheral.broadcastCadence = settings.broadcastCadence
        peripheral.setAdvertisedName(settings.kickrRunMode ? "KICKR RUN" : "DomyosBridge")
        snapshot.autoIncline = settings.autoIncline
        snapshot.targetSpeedKmh = settings.targetSpeedKmh
        snapshot.targetInclinePercent = settings.targetInclinePercent
        configure()
    }

    public func start() {
        guard !started else { return }
        started = true
        sensors.start()
        log("CONTROLLER ready")
        publish()
    }

    public func stop() {
        treadmill.stopBelt()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.treadmill.disconnect()
            self.peripheral.stop()
            self.sensors.stop()
        }
    }

    public func startBelt() {
        snapshot.targetSpeedKmh = treadmill.targetSpeedKmh
        snapshot.targetInclinePercent = treadmill.targetInclinePercent
        treadmill.startBelt()
        lastCommandAt = Date()
        log("START belt")
        publish()
    }

    public func stopBelt() {
        treadmill.stopBelt()
        log("STOP belt")
        publish()
    }

    public func emergencyStop() {
        snapshot.autoIncline = false
        treadmill.stopBelt()
        pendingIncline = nil
        inclineWorkItem?.cancel()
        log("EMERGENCY STOP")
        publish()
    }

    public func setSpeed(_ speedKmh: Double) {
        let clamped = min(settings.maxSpeedKmh, max(0, speedKmh))
        snapshot.targetSpeedKmh = clamped
        treadmill.setSpeed(clamped)
        lastCommandAt = Date()
        log(String(format: "SET speed %.1f km/h", clamped))
        publish()
    }

    public func adjustSpeed(by delta: Double) {
        setSpeed(snapshot.targetSpeedKmh + delta)
    }

    public func setIncline(_ inclinePercent: Double) {
        if snapshot.autoIncline {
            snapshot.autoIncline = false
            log("AUTO INCLINE off (manual)")
        }
        snapshot.requestedInclinePercent = nil
        applyIncline(inclinePercent, fromZwift: false)
    }

    public func adjustIncline(by delta: Double) {
        let current = latestMetrics.inclinePercent
        setIncline(current + delta)
    }

    public func setAutoIncline(_ enabled: Bool) {
        guard snapshot.autoIncline != enabled else { return }
        snapshot.autoIncline = enabled
        if enabled {
            snapshot.targetInclinePercent = latestMetrics.inclinePercent
            snapshot.requestedInclinePercent = nil
        }
        log("AUTO INCLINE \(enabled ? "on" : "off")")
        publish()
    }

    public func updateSettings(_ newSettings: BridgeSettings) {
        settings = newSettings
        inclinePolicy = InclinePolicy(
            minPercent: newSettings.minInclinePercent,
            maxPercent: newSettings.maxInclinePercent,
            stepPercent: newSettings.inclineStepPercent
        )
        treadmill.strideMeters = newSettings.strideMeters
        peripheral.rscFormat = newSettings.rscFormat
        peripheral.setBroadcastCadence(newSettings.broadcastCadence)
        peripheral.setAdvertisedName(newSettings.kickrRunMode ? "KICKR RUN" : "DomyosBridge")
        snapshot.autoIncline = newSettings.autoIncline
        snapshot.targetSpeedKmh = min(newSettings.maxSpeedKmh, max(0, newSettings.targetSpeedKmh))
        snapshot.targetInclinePercent = inclinePolicy.clamped(newSettings.targetInclinePercent)
        treadmill.setDesiredTargets(
            speedKmh: snapshot.targetSpeedKmh,
            inclinePercent: snapshot.targetInclinePercent
        )
        publish()
    }

    // MARK: - Wiring

    private func configure() {
        treadmill.onMetrics = { [weak self] metrics in
            self?.handleMetrics(metrics)
        }
        treadmill.onLog = { [weak self] message in
            self?.log("TREADMILL \(message)")
        }
        treadmill.onConnectionChanged = { [weak self] connected in
            guard let self else { return }
            snapshot.treadmillConnected = connected
            if !connected {
                log("TREADMILL disconnected")
            }
            publish()
        }
        treadmill.onConsoleEvent = { [weak self] code in
            self?.handleConsoleEvent(code)
        }

        peripheral.onControl = { [weak self] opcode, payload in
            self?.handleControl(opcode, payload) ?? 0x02
        }
        peripheral.onSubscribed = { [weak self] subscribed in
            guard let self, snapshot.zwiftSubscribed != subscribed else { return }
            snapshot.zwiftSubscribed = subscribed
            log("ZWIFT \(subscribed ? "subscribed" : "unsubscribed")")
            publish()
        }
        peripheral.onRSCNotifyResult = { [weak self] ok in
            guard let self, snapshot.rscNotifyOK != ok else { return }
            snapshot.rscNotifyOK = ok
            log("RSC NOTIFY \(ok ? "ok" : "queue full")")
            publish()
        }
        peripheral.onCharacteristicSubscription = { [weak self] uuid, subscribed in
            guard let self else { return }
            let key = uuid.uppercased()
            if key.hasPrefix("2ACD") { snapshot.zwiftSpeedSubscribed = subscribed }
            if key.hasPrefix("2A53") { snapshot.zwiftCadenceSubscribed = subscribed }
            if key.hasPrefix("2A37") { snapshot.zwiftHRSubscribed = subscribed }
            if key.hasPrefix("2AD9") { snapshot.zwiftControlSubscribed = subscribed }
            let status =
                "speed=\(snapshot.zwiftSpeedSubscribed) cadence=\(snapshot.zwiftCadenceSubscribed) hr=\(snapshot.zwiftHRSubscribed) control=\(snapshot.zwiftControlSubscribed)"
            if status != lastZwiftStatusLog {
                lastZwiftStatusLog = status
                log("ZWIFT STATUS \(status)")
            }
            publish()
        }
        peripheral.log = { [weak self] message in
            self?.log("BRIDGE \(message)")
        }

        sensors.onHeartRate = { [weak self] heartRate in
            self?.handleHeartRate(heartRate)
        }
        sensors.onCadence = { [weak self] cadence in
            self?.handleCadence(cadence)
        }
        sensors.onCandidatesChanged = { [weak self] candidates in
            self?.onSensorCandidates?(candidates)
        }
        sensors.onSourceChanged = { [weak self] heartRate, cadence in
            guard let self else { return }
            snapshot.heartRateSource = heartRate?.name
            snapshot.cadenceSource = cadence?.name
            if heartRate == nil {
                currentHeartRate = nil
                latestMetrics.heartRate = nil
                snapshot.metrics.heartRate = nil
            }
            if cadence == nil {
                currentCadence = nil
                lastLoggedCadence = nil
                snapshot.cadenceMeasured = false
                latestMetrics.cadence = 0
                snapshot.metrics.cadence = 0
            }
            log("SENSORS HR=\(heartRate?.name ?? "none") CAD=\(cadence?.name ?? "none")")
            onSensorSelection?(heartRate, cadence)
            peripheral.update(latestMetrics)
            publish()
        }
        sensors.onLog = { [weak self] message in
            self?.log("SENSOR \(message)")
        }
    }

    public func selectHeartRate(_ id: String?) {
        sensors.selectHeartRate(id)
    }

    public func selectCadence(_ id: String?) {
        sensors.selectCadence(id)
    }

    public func rescanSensors() {
        sensors.rescan()
    }

    private func handleHeartRate(_ heartRate: UInt8) {
        currentHeartRate = heartRate
        latestMetrics.heartRate = heartRate
        snapshot.metrics.heartRate = heartRate
        peripheral.update(latestMetrics)
        publish()
    }

    private func handleCadence(_ cadence: UInt8) {
        // Garmin Virtual Run interleaves valid cadence with zero frames when
        // step detection is uncertain. Ignore zeros and hold the last valid
        // value; the treadmill estimate covers a genuinely stopped belt.
        guard cadence > 0 else { return }
        currentCadence = cadence
        lastCadenceAt = Date()
        snapshot.cadenceMeasured = true
        latestMetrics.cadence = cadence
        snapshot.metrics.cadence = cadence
        if lastLoggedCadence != cadence {
            lastLoggedCadence = cadence
            log("CADENCE \(cadence) spm")
        }
        peripheral.update(latestMetrics)
        publish()
    }

    private func handleMetrics(_ metrics: BridgeMetrics) {
        if Date().timeIntervalSince(lastCadenceAt) > 15.0 {
            currentCadence = nil
            snapshot.cadenceMeasured = false
        }

        var merged = metrics
        merged.heartRate = currentHeartRate ?? metrics.heartRate
        if let currentCadence {
            merged.cadence = currentCadence
        } else if metrics.speedKmh > 0.1 {
            merged.cadence = metrics.cadence
        } else {
            merged.cadence = 0
        }
        if settings.testCadence {
            merged.cadence = 160
        }
        latestMetrics = merged
        snapshot.metrics = merged

        let now = Date()
        if now.timeIntervalSince(lastCommandAt) > 1.5 {
            // Do not overwrite the target with 0 when the belt stops: the app
            // needs the last target for the next start.
            if metrics.speedKmh > 0.1, abs(metrics.speedKmh - snapshot.targetSpeedKmh) > 0.3 {
                snapshot.targetSpeedKmh = metrics.speedKmh
                log(String(format: "CONSOLE speed %.1f km/h", metrics.speedKmh))
            }
            if abs(metrics.inclinePercent - snapshot.targetInclinePercent) > inclinePolicy.deadbandPercent {
                if snapshot.autoIncline {
                    snapshot.autoIncline = false
                    log("CONSOLE incline override -> auto off")
                }
                snapshot.targetInclinePercent = metrics.inclinePercent
            }
        }

        peripheral.update(merged)
        publish()
    }

    private func handleConsoleEvent(_ code: UInt8) {
        switch code {
        case 0x06:
            log("CONSOLE start")
        case 0x07:
            log("CONSOLE stop")
        case 0x0C, 0x0D, 0x12, 0x13, 0x14, 0x15, 0x1A, 0x1B, 0x1C, 0x1D:
            if snapshot.autoIncline {
                snapshot.autoIncline = false
                log("CONSOLE incline -> auto off")
                publish()
            }
        case 0x08, 0x09, 0x0E, 0x0F, 0x10, 0x11, 0x16, 0x17, 0x18, 0x19:
            log("CONSOLE speed")
        default:
            log(String(format: "CONSOLE event 0x%02X", code))
        }
    }

    private func handleControl(_ opcode: UInt8, _ payload: Data) -> UInt8 {
        switch opcode {
        case 0x00:
            return 0x01
        case 0x01:
            stopBelt()
            return 0x01
        case 0x02:
            guard payload.count >= 2 else { return 0x03 }
            guard settings.allowZwiftSpeed else { return 0x02 }
            let raw = UInt16(payload[payload.startIndex]) | (UInt16(payload[payload.startIndex + 1]) << 8)
            setSpeed(Double(raw) / 100)
            return 0x01
        case 0x03:
            guard payload.count >= 2 else { return 0x03 }
            guard snapshot.autoIncline else { return 0x02 }
            let raw = UInt16(payload[payload.startIndex]) | (UInt16(payload[payload.startIndex + 1]) << 8)
            let requested = Double(Int16(bitPattern: raw)) / 10
            snapshot.requestedInclinePercent = requested
            applyIncline(requested, fromZwift: true)
            return 0x01
        case 0x07:
            startBelt()
            return 0x01
        case 0x08:
            stopBelt()
            return 0x01
        default:
            return 0x02
        }
    }

    // MARK: - Incline

    private func applyIncline(_ requested: Double, fromZwift: Bool) {
        guard
            let target = inclinePolicy.target(
                forRequested: requested,
                currentApplied: latestMetrics.inclinePercent
            )
        else {
            snapshot.targetInclinePercent = latestMetrics.inclinePercent
            publish()
            return
        }

        let now = Date()
        let remaining = settings.inclineRateLimitSeconds - now.timeIntervalSince(lastInclineCommandAt)
        if remaining > 0 {
            pendingIncline = target
            pendingInclineFromZwift = fromZwift
            scheduleIncline(after: remaining)
            return
        }
        sendIncline(target, requested: requested)
    }

    private func scheduleIncline(after delay: TimeInterval) {
        inclineWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, let target = self.pendingIncline else { return }
            self.pendingIncline = nil
            if self.pendingInclineFromZwift && !self.snapshot.autoIncline {
                self.pendingInclineFromZwift = false
                return
            }
            self.pendingInclineFromZwift = false
            self.sendIncline(target, requested: target)
        }
        inclineWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.1, delay), execute: item)
    }

    private func sendIncline(_ target: Double, requested: Double) {
        pendingInclineFromZwift = false
        treadmill.setIncline(target)
        lastInclineCommandAt = Date()
        lastCommandAt = Date()
        snapshot.targetInclinePercent = target
        log(String(format: "INCLINE requested %.1f %% -> applied %.1f %%", requested, target))
        publish()
    }

    private func publish() {
        onSnapshot?(snapshot)
    }

    private func log(_ message: String) {
        onLog?(message)
    }
}
