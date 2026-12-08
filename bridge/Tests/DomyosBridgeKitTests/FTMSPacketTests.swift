import Foundation
import Testing

@testable import DomyosBridgeKit

@Suite("FTMS/RSC packets")
struct FTMSPacketTests {
    @Test func rscFeatureAdvertisesTotalDistance() {
        #expect(FTMSPackets.rscFeatureData() == Data([0x02, 0x00]))
    }

    @Test func rscMeasurementEncodesSpeedCadenceAndDistance() {
        let metrics = BridgeMetrics(speedKmh: 4.0, cadence: 160)
        #expect(
            FTMSPackets.rscMeasurement(metrics)
                == Data([0x02, 0x1C, 0x01, 0xA0, 0x00, 0x00, 0x00, 0x00])
        )
    }

    @Test func rscMeasurementUsesLittleEndianSpeed() {
        let metrics = BridgeMetrics(speedKmh: 10.0, cadence: 170)
        #expect(
            FTMSPackets.rscMeasurement(metrics)
                == Data([0x02, 0xC7, 0x02, 0xAA, 0x00, 0x00, 0x00, 0x00])
        )
    }

    @Test func rscMeasurementSendsDistanceInDecimetres() {
        let metrics = BridgeMetrics(speedKmh: 4.0, distanceMeters: 211, cadence: 160)
        #expect(
            FTMSPackets.rscMeasurement(metrics)
                == Data([0x02, 0x1C, 0x01, 0xA0, 0x3E, 0x08, 0x00, 0x00])
        )
    }

    @Test func rscMeasurementKeepsCadenceWhenStopped() {
        let metrics = BridgeMetrics(speedKmh: 0, cadence: 120)
        #expect(
            FTMSPackets.rscMeasurement(metrics)
                == Data([0x02, 0x00, 0x00, 0x78, 0x00, 0x00, 0x00, 0x00])
        )
    }

    @Test func rscStrideFormatUsesCentimetresAndRunningFlag() {
        let metrics = BridgeMetrics(speedKmh: 4.0, cadence: 160)
        // Stride is a full stride (two steps): 1.111 m/s ÷ 1.333 strides/s = 83 cm.
        #expect(
            FTMSPackets.rscMeasurement(metrics, format: .strideRunning)
                == Data([0x07, 0x1C, 0x01, 0xA0, 0x53, 0x00, 0x00, 0x00, 0x00, 0x00])
        )
    }

    @Test func rscMinimalFormatHasNoOptionalFields() {
        let metrics = BridgeMetrics(speedKmh: 4.0, distanceMeters: 211, cadence: 160)
        #expect(
            FTMSPackets.rscMeasurement(metrics, format: .minimal)
                == Data([0x00, 0x1C, 0x01, 0xA0])
        )
    }
}
