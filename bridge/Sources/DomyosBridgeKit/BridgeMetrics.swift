import Foundation

public struct BridgeMetrics: Equatable, Sendable {
    public var speedKmh: Double
    public var inclinePercent: Double
    public var heartRate: UInt8?
    public var elapsedSeconds: UInt16
    public var distanceMeters: UInt32
    public var cadence: UInt8

    public init(
        speedKmh: Double = 0,
        inclinePercent: Double = 0,
        heartRate: UInt8? = nil,
        elapsedSeconds: UInt16 = 0,
        distanceMeters: UInt32 = 0,
        cadence: UInt8 = 0
    ) {
        self.speedKmh = speedKmh
        self.inclinePercent = inclinePercent
        self.heartRate = heartRate
        self.elapsedSeconds = elapsedSeconds
        self.distanceMeters = distanceMeters
        self.cadence = cadence
    }

    public static let zero = BridgeMetrics()
}
