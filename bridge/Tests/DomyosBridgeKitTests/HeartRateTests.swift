import Foundation
import Testing

@testable import DomyosBridgeKit

@Suite("Heart rate")
struct HeartRateTests {
    @Test func parsesUInt8HeartRate() {
        #expect(HeartRateCentral.parseHeartRate(Data([0x00, 142])) == 142)
    }

    @Test func parsesUInt16HeartRate() {
        #expect(HeartRateCentral.parseHeartRate(Data([0x01, 0x2C, 0x01])) == 255)
        #expect(HeartRateCentral.parseHeartRate(Data([0x01, 0x2C, 0x00])) == 44)
    }

    @Test func rejectsShortMeasurement() {
        #expect(HeartRateCentral.parseHeartRate(Data([0x00])) == nil)
        #expect(HeartRateCentral.parseHeartRate(Data([0x01, 0x2C])) == nil)
    }

    @Test func parsesRSCCadence() {
        #expect(HeartRateCentral.parseCadence(Data([0x00, 0x1C, 0x01, 0xA0])) == 160)
    }

    @Test func rejectsShortCadence() {
        #expect(HeartRateCentral.parseCadence(Data([0x00, 0x1C, 0x01])) == nil)
    }
}
