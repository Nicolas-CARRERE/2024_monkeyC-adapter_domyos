import CoreBluetooth
import Foundation

setbuf(stdout, nil)

// FTMS + RSC spike: advertises a virtual treadmill with fixed values.
// Run with: swift spikes/ftms/main.swift
// Stop with Ctrl-C, or wait for the 30-second auto-exit.

final class FTMSPeripheral: NSObject, CBPeripheralManagerDelegate {
    private var manager: CBPeripheralManager!
    private var treadmillData: CBMutableCharacteristic!
    private var rscData: CBMutableCharacteristic!
    private var controlPoint: CBMutableCharacteristic!
    private var timer: Timer?
    private var tick = 0
    private var advertisingRequested = false

    override init() {
        super.init()
        print("INIT")
        manager = CBPeripheralManager(delegate: self, queue: nil)
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        print("STATE \(peripheral.state.rawValue)")
        guard peripheral.state == .poweredOn else { return }
        addServices()
    }

    private func addServices() {
        let ftms = CBMutableService(type: CBUUID(string: "1826"), primary: true)

        let feature = CBMutableCharacteristic(
            type: CBUUID(string: "2ACC"),
            properties: [.read],
            value: featureData(),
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
            value: speedRangeData(),
            permissions: [.readable]
        )
        let inclineRange = CBMutableCharacteristic(
            type: CBUUID(string: "2AD5"),
            properties: [.read],
            value: inclineRangeData(),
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
        let rscFeature = CBMutableCharacteristic(
            type: CBUUID(string: "2A54"),
            properties: [.read],
            value: Data([0x00, 0x00]),
            permissions: [.readable]
        )
        rscData = CBMutableCharacteristic(
            type: CBUUID(string: "2A53"),
            properties: [.notify],
            value: nil,
            permissions: []
        )
        rsc.characteristics = [rscFeature, rscData]

        manager.add(ftms)
        manager.add(rsc)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            print("ADD ERROR \(service.uuid): \(error)")
            return
        }
        print("ADDED \(service.uuid)")
        guard !advertisingRequested else { return }
        advertisingRequested = true
        manager.startAdvertising([
            CBAdvertisementDataLocalNameKey: "DomyosBridge",
            CBAdvertisementDataServiceUUIDsKey: [CBUUID(string: "1826"), CBUUID(string: "1814")],
        ])
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error {
            print("ADV ERROR \(error)")
        } else {
            print("ADVERTISING as DomyosBridge")
        }
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic
    ) {
        print("SUBSCRIBE \(characteristic.uuid) central=\(central.identifier)")
        startTimerIfNeeded()
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic
    ) {
        print("UNSUBSCRIBE \(characteristic.uuid) central=\(central.identifier)")
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        print("READY to update")
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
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

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            let value = request.value ?? Data()
            print(
                "WRITE \(request.characteristic.uuid) \(value.map { String(format: "%02X", $0) }.joined(separator: " "))"
            )
            peripheral.respond(to: request, withResult: .success)

            if request.characteristic.uuid == CBUUID(string: "2AD9"), let opcode = value.first {
                let response = Data([0x80, opcode, 0x01])
                _ = manager.updateValue(response, for: controlPoint, onSubscribedCentrals: nil)
            }
        }
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        print("TX START")
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.send()
        }
    }

    private func send() {
        tick += 1
        let speedKmh = 4.0
        let incline = 3.0
        let distance = UInt32(tick)  // metres, for the spike
        let elapsed = UInt16(tick)
        let ftms = treadmillPacket(
            speedKmh: speedKmh,
            inclinePercent: incline,
            distanceMeters: distance,
            heartRate: nil,
            elapsedSeconds: elapsed
        )
        let rsc = rscPacket(speedKmh: speedKmh, cadence: 160)
        let ftmsOK = manager.updateValue(ftms, for: treadmillData, onSubscribedCentrals: nil)
        let rscOK = manager.updateValue(rsc, for: rscData, onSubscribedCentrals: nil)
        print("TX \(tick) ftms=\(ftmsOK) rsc=\(rscOK)")
    }

    private func featureData() -> Data {
        var supported: UInt32 = 0
        supported |= 1 << 2  // total distance
        supported |= 1 << 3  // inclination
        supported |= 1 << 10  // heart rate
        supported |= 1 << 12  // elapsed time
        var target: UInt32 = 0
        target |= 1 << 0  // speed target
        target |= 1 << 1  // inclination target
        return Data(le32(supported) + le32(target))
    }

    private func speedRangeData() -> Data {
        // min 0, max 18.00 km/h, increment 0.10 km/h
        Data(le16(0) + le16(1800) + le16(10))
    }

    private func inclineRangeData() -> Data {
        // min 0.0 %, max 10.0 %, increment 0.5 %
        Data(le16s(0) + le16s(100) + le16(5))
    }

    private func treadmillPacket(
        speedKmh: Double,
        inclinePercent: Double,
        distanceMeters: UInt32,
        heartRate: UInt8?,
        elapsedSeconds: UInt16
    ) -> Data {
        var flags: UInt16 = 0
        flags |= 0x0004  // total distance
        flags |= 0x0008  // inclination + ramp angle
        flags |= 0x0400  // elapsed time
        if heartRate != nil { flags |= 0x0100 }

        var payload: [UInt8] = []
        payload += le16(flags)
        payload += le16(UInt16((speedKmh * 100).rounded()))
        payload += le24(distanceMeters)
        payload += le16s(Int16((inclinePercent * 10).rounded()))
        payload += le16s(0)  // ramp angle
        if let heartRate { payload.append(heartRate) }
        payload += le16(elapsedSeconds)
        return Data(payload)
    }

    private func rscPacket(speedKmh: Double, cadence: UInt8) -> Data {
        let speedMs = UInt16((speedKmh / 3.6 * 256).rounded())
        var payload: [UInt8] = [0x00]  // no stride, no distance, no status
        payload += le16(speedMs)
        payload.append(cadence)
        return Data(payload)
    }

    private func le16(_ value: UInt16) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)]
    }

    private func le16s(_ value: Int16) -> [UInt8] {
        le16(UInt16(bitPattern: value))
    }

    private func le24(_ value: UInt32) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF)]
    }

    private func le32(_ value: UInt32) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF)]
    }
}

let peripheral = FTMSPeripheral()
Timer.scheduledTimer(withTimeInterval: 300, repeats: false) { _ in
    print("AUTO EXIT")
    exit(0)
}
RunLoop.main.run()
