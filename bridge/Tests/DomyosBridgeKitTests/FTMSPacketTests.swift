import Foundation
import Testing

@testable import DomyosBridgeKit

@Suite("FTMS/RSC packets")
struct FTMSPacketTests {
    @Test func rscFeatureAdvertisesFullMeasurement() {
        #expect(FTMSPackets.rscFeatureData() == Data([0x07, 0x00]))
    }

    @Test func rscMeasurementEncodesSpeedCadenceStrideAndStatus() {
        let metrics = BridgeMetrics(speedKmh: 4.0, cadence: 160)
        #expect(
            FTMSPackets.rscMeasurement(metrics)
                == Data([0x07, 0x1C, 0x01, 0xA0, 0xA1, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01])
        )
    }

    @Test func rscMeasurementUsesLittleEndianSpeed() {
        let metrics = BridgeMetrics(speedKmh: 10.0, cadence: 170)
        #expect(
            FTMSPackets.rscMeasurement(metrics)
                == Data([0x07, 0xC7, 0x02, 0xAA, 0xD4, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01])
        )
    }

    @Test func rscMeasurementKeepsCadenceWhenStopped() {
        let metrics = BridgeMetrics(speedKmh: 0, cadence: 120)
        #expect(
            FTMSPackets.rscMeasurement(metrics)
                == Data([0x07, 0x00, 0x00, 0x78, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        )
    }
}
