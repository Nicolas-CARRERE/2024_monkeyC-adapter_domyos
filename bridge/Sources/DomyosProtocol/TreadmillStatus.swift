/// Decoded `F0 BC` status frame from a Domyos-TC console.
public struct TreadmillStatus: Equatable, Sendable {
    public static let frameLength = 26

    public let speedKmh: Double
    public let inclinePercent: Double
    public let elapsedSeconds: Int
    public let heartRate: Int?
    /// True when the reported speed is non-zero. The console's session flag is
    /// not a reliable running indicator.
    public let isRunning: Bool
    /// Raw distance field (offset 12, big-endian). Scaling is not validated yet.
    public let distanceRaw: UInt16
    /// Raw calories field (offset 10, big-endian). Scaling is not validated yet.
    public let caloriesRaw: UInt16
    public let raw: [UInt8]

    public init(frame: [UInt8]) throws {
        guard frame.count == Self.frameLength else {
            throw DomyosProtocolError.invalidLength(frame.count)
        }
        guard frame[0] == 0xF0, frame[1] == 0xBC else {
            throw DomyosProtocolError.invalidHeader(Array(frame.prefix(2)))
        }

        let expected = DomyosChecksum.compute(frame.prefix(Self.frameLength - 1))
        let actual = frame[Self.frameLength - 1]
        guard expected == actual else {
            throw DomyosProtocolError.invalidChecksum(expected: expected, actual: actual)
        }

        raw = frame
        speedKmh = Double(frame[7]) / 10.0
        inclinePercent = Self.decodeIncline(high: frame[2], low: frame[3])
        elapsedSeconds = Int(frame[20])
        heartRate = frame[18] == 0 ? nil : Int(frame[18])
        isRunning = frame[7] != 0
        distanceRaw = (UInt16(frame[12]) << 8) | UInt16(frame[13])
        caloriesRaw = (UInt16(frame[10]) << 8) | UInt16(frame[11])
    }

    /// Incline is encoded with 1000 = 0.0 %. A raw value of 0 is a sentinel
    /// observed while the belt is stopped.
    private static func decodeIncline(high: UInt8, low: UInt8) -> Double {
        let rawValue = (UInt16(high) << 8) | UInt16(low)
        let percent: Double
        if rawValue == 0 {
            percent = 0
        } else if rawValue > 10_000 {
            percent = (Double(rawValue) - 65_512.0) / 10.0
        } else {
            percent = (Double(rawValue) - 1_000.0) / 10.0
        }
        return max(0, percent)
    }
}
