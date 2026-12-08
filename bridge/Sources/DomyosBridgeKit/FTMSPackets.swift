import Foundation

/// Layout variants of the RSC Measurement notification. Kept switchable to
/// find the shape a given client accepts; `.distanceOnly` matches QZ.
public enum RSCFormat: String, CaseIterable, Sendable {
    case distanceOnly
    case strideRunning
    case minimal
}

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
        // Total distance only, like QZ's virtual treadmill. Advertising a
        // stride length makes some clients derive cadence from it instead of
        // the mandatory cadence field.
        Data([0x02, 0x00])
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

    static func rscMeasurement(_ metrics: BridgeMetrics, format: RSCFormat = .distanceOnly) -> Data {
        let speedMs = UInt16((metrics.speedKmh / 3.6 * 256).rounded())
        // Total distance resolution is 1/10 m.
        let distance = UInt32(min(Double(UInt32.max), (Double(metrics.distanceMeters) * 10).rounded()))
        var payload: [UInt8] = []
        switch format {
        case .minimal:
            payload = [0x00]  // neither stride length nor distance
            payload += le16(speedMs)
            payload.append(metrics.cadence)
        case .distanceOnly:
            // Total distance present, no stride length and no walking/running
            // status; Zwift reads cadence from the mandatory field.
            payload = [0x02]
            payload += le16(speedMs)
            payload.append(metrics.cadence)
            payload += le32(distance)
        case .strideRunning:
            // Stride length and distance present, running status set. Stride
            // length is a full stride (two steps) in 1/100 m.
            payload = [0x07]
            payload += le16(speedMs)
            payload.append(metrics.cadence)
            payload += le16(rscStrideCentimeters(metrics))
            payload += le32(distance)
        }
        return Data(payload)
    }

    static func rscStrideCentimeters(_ metrics: BridgeMetrics) -> UInt16 {
        guard metrics.cadence > 0, metrics.speedKmh > 0.1 else { return 0 }
        let metersPerSecond = metrics.speedKmh / 3.6
        let stridesPerSecond = Double(metrics.cadence) / 120.0
        let centimeters = metersPerSecond / stridesPerSecond * 100
        return UInt16(min(Double(UInt16.max), centimeters.rounded()))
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
