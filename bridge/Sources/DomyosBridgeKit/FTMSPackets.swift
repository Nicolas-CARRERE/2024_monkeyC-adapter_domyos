import Foundation

enum FTMSPackets {
    static func featureData() -> Data {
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

    static func speedRangeData() -> Data {
        // min 0, max 18.00 km/h, increment 0.10 km/h
        Data(le16(0) + le16(1800) + le16(10))
    }

    static func inclineRangeData() -> Data {
        // min 0.0 %, max 10.0 %, increment 0.5 %
        Data(le16s(0) + le16s(100) + le16(5))
    }

    static func rscFeatureData() -> Data {
        // Instantaneous stride length, total distance, walking/running status.
        Data([0x07, 0x00])
    }

    static func treadmillData(_ metrics: BridgeMetrics) -> Data {
        var flags: UInt16 = 0
        flags |= 0x0004  // total distance
        flags |= 0x0008  // inclination + ramp angle
        flags |= 0x0400  // elapsed time
        if metrics.heartRate != nil { flags |= 0x0100 }

        var payload: [UInt8] = []
        payload += le16(flags)
        payload += le16(UInt16((metrics.speedKmh * 100).rounded()))
        payload += le24(metrics.distanceMeters)
        payload += le16s(Int16((metrics.inclinePercent * 10).rounded()))
        payload += le16s(0)  // ramp angle
        if let heartRate = metrics.heartRate { payload.append(heartRate) }
        payload += le16(metrics.elapsedSeconds)
        return Data(payload)
    }

    static func rscMeasurement(_ metrics: BridgeMetrics) -> Data {
        let speedMs = UInt16((metrics.speedKmh / 3.6 * 256).rounded())
        var payload: [UInt8] = [0x07]  // stride length, distance, walking/running status
        payload += le16(speedMs)
        payload.append(metrics.cadence)

        let stride: UInt16
        if metrics.cadence > 0, metrics.speedKmh > 0.1 {
            let speedMps = metrics.speedKmh / 3.6
            let stepsPerSecond = Double(metrics.cadence) / 60.0
            stride = UInt16(min(Double(UInt16.max), (speedMps / stepsPerSecond * 1000).rounded()))
        } else {
            stride = 0
        }
        payload += le16(stride)
        payload += le32(metrics.distanceMeters)
        payload.append(metrics.speedKmh > 0.1 ? 0x01 : 0x00)
        return Data(payload)
    }

    private static func le16(_ value: UInt16) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)]
    }

    private static func le16s(_ value: Int16) -> [UInt8] {
        le16(UInt16(bitPattern: value))
    }

    private static func le24(_ value: UInt32) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF)]
    }

    private static func le32(_ value: UInt32) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF)]
    }
}
