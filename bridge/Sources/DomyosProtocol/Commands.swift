/// Command frames for a Domyos-TC console.
///
/// Every frame carries an additive checksum in its last byte. The console
/// treats BLE writes as a byte stream, so a full frame may be split at 20
/// bytes when the ATT MTU is small.
public enum DomyosCommand {
    public static let noOp: [UInt8] = [0xF0, 0xAC, 0x9C]
    public static let stop: [UInt8] = [0xF0, 0xC8, 0x00, 0xB8]

    /// Base init sequence. It sets speed and incline to zero, so it must only
    /// be sent while the belt is stopped.
    public static let baseInit: [[UInt8]] = [
        [0xF0, 0xC8, 0x01, 0xB9],
        [0xF0, 0xC9, 0xB9],
        [0xF0, 0xA3, 0x93],
        [0xF0, 0xA4, 0x94],
        [0xF0, 0xA5, 0x95],
        [0xF0, 0xAB, 0x9B],
        [0xF0, 0xC4, 0x03, 0xB7],
    ]

    /// Sets the target speed and incline. Values are clamped to a conservative
    /// encoding range (0...25 km/h, 0...30 %); callers must still apply the
    /// console's advertised speed and incline limits.
    public static func forceSpeedIncline(speedKmh: Double, inclinePercent: Double) -> [UInt8] {
        var frame: [UInt8] = [
            0xF0, 0xAD, 0xFF, 0xFF, 0x00, 0x00, 0xFF, 0xFF,
            0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
            0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00,
        ]

        let speed = tenths(speedKmh, lower: 0, upper: 25)
        let incline = tenths(inclinePercent, lower: 0, upper: 30)

        frame[4] = UInt8((speed >> 8) & 0xFF)
        frame[5] = UInt8(speed & 0xFF)
        frame[13] = UInt8((incline >> 8) & 0xFF)
        frame[14] = UInt8(incline & 0xFF)
        frame[22] = DomyosChecksum.compute(frame.prefix(22))
        return frame
    }

    /// Full start sequence used by the official app. It ramps from 0.5 km/h
    /// to the requested speed. Each element is a complete frame with checksum.
    public static func startSequence(speedKmh: Double, inclinePercent: Double) -> [[UInt8]] {
        let force = forceSpeedIncline(speedKmh: speedKmh, inclinePercent: inclinePercent)
        return [force, startA, startB, startC, force]
    }

    /// Start sequence split into BLE-sized chunks, in write order.
    public static func startChunks(speedKmh: Double, inclinePercent: Double, maxChunkSize: Int = 20) -> [[UInt8]] {
        startSequence(speedKmh: speedKmh, inclinePercent: inclinePercent)
            .flatMap { chunks($0, maxSize: maxChunkSize) }
    }

    public static func chunks(_ payload: [UInt8], maxSize: Int = 20) -> [[UInt8]] {
        guard maxSize > 0 else { return [] }
        return stride(from: 0, to: payload.count, by: maxSize).map { start in
            Array(payload[start..<min(start + maxSize, payload.count)])
        }
    }

    private static func tenths(_ value: Double, lower: Double, upper: Double) -> UInt16 {
        let clamped = min(max(value, lower), upper)
        return UInt16((clamped * 10).rounded())
    }

    // F0 CB ... + 00 01 ... (27 bytes, checksum 0xB6)
    private static let startA: [UInt8] = [
        0xF0, 0xCB, 0x02, 0x00, 0x08, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
        0xFF, 0xFF, 0x01, 0x00, 0x00, 0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xB6,
    ]

    // F0 AD ... 00 05 ... + FF FF (23 bytes, checksum 0x94)
    private static let startB: [UInt8] = [
        0xF0, 0xAD, 0xFF, 0xFF, 0x00, 0x05, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0x00, 0xFF,
        0xFF, 0xFF, 0x01, 0xFF, 0xFF, 0xFF, 0x94,
    ]

    // F0 CB ... + FF FF (27 bytes, checksum 0xBD)
    private static let startC: [UInt8] = [
        0xF0, 0xCB, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01, 0x00,
        0x14, 0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xBD,
    ]
}
