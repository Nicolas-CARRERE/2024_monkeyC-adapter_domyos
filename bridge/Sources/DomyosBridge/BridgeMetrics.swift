import Foundation

struct BridgeMetrics: Equatable {
    var speedKmh: Double = 0
    var inclinePercent: Double = 0
    var heartRate: UInt8?
    var elapsedSeconds: UInt16 = 0
    var distanceMeters: UInt32 = 0
    var cadence: UInt8 = 0

    static let zero = BridgeMetrics()
}
