/// Maps a requested incline (for example from Zwift terrain) to a value the
/// treadmill can apply: clamped to the machine range, quantised to its step,
/// and suppressed when the change is below the deadband.
public struct InclinePolicy: Equatable, Sendable {
    public var minPercent: Double
    public var maxPercent: Double
    public var stepPercent: Double
    public var deadbandPercent: Double

    public init(
        minPercent: Double = 0,
        maxPercent: Double = 10,
        stepPercent: Double = 0.5,
        deadbandPercent: Double = 0.5
    ) {
        self.minPercent = minPercent
        self.maxPercent = maxPercent
        self.stepPercent = stepPercent
        self.deadbandPercent = deadbandPercent
    }

    public func clamped(_ requested: Double) -> Double {
        min(max(requested, minPercent), maxPercent)
    }

    public func quantized(_ value: Double) -> Double {
        guard stepPercent > 0 else { return clamped(value) }
        let steps = ((value - minPercent) / stepPercent).rounded()
        return clamped(minPercent + steps * stepPercent)
    }

    /// Returns the target to send, or nil when the current applied incline is
    /// already close enough.
    public func target(forRequested requested: Double, currentApplied: Double) -> Double? {
        let target = quantized(requested)
        guard abs(target - currentApplied) >= deadbandPercent else { return nil }
        return target
    }
}
