import Testing

@testable import DomyosBridgeKit

@Suite("Incline policy")
struct InclinePolicyTests {
    let policy = InclinePolicy(minPercent: 0, maxPercent: 10, stepPercent: 0.5, deadbandPercent: 0.5)

    @Test func clampsDownhillToMinimum() {
        #expect(policy.quantized(-5) == 0)
    }

    @Test func clampsAboveMaximum() {
        #expect(policy.quantized(15) == 10)
    }

    @Test func quantizesToHalfPercentSteps() {
        #expect(policy.quantized(3.2) == 3.0)
        #expect(policy.quantized(3.3) == 3.5)
        #expect(policy.quantized(3.8) == 4.0)
    }

    @Test func suppressesSmallChanges() {
        #expect(policy.target(forRequested: 3.2, currentApplied: 3.0) == nil)
        #expect(policy.target(forRequested: 3.0, currentApplied: 3.0) == nil)
    }

    @Test func emitsChangesAboveDeadband() {
        #expect(policy.target(forRequested: 4.0, currentApplied: 3.0) == 4.0)
        #expect(policy.target(forRequested: 0.0, currentApplied: 3.0) == 0.0)
        #expect(policy.target(forRequested: 12.0, currentApplied: 6.0) == 10.0)
    }

    @Test func customRangeAndStep() {
        let custom = InclinePolicy(minPercent: 1, maxPercent: 6, stepPercent: 1, deadbandPercent: 0.1)
        #expect(custom.quantized(-5) == 1)
        #expect(custom.quantized(4.4) == 4)
        #expect(custom.quantized(4.6) == 5)
        #expect(custom.quantized(9) == 6)
    }
}
