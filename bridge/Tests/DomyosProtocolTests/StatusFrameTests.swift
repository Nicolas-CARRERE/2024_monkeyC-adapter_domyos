import Testing

@testable import DomyosProtocol

@Suite("Status frame")
struct StatusFrameTests {
    let stopped = bytes("F0 BC 00 00 00 64 00 00 00 3C 00 00 00 00 0A 00 00 00 00 00 00 01 00 00 01 58")
    let running = bytes("F0 BC 04 06 00 64 00 28 00 3C 00 00 00 00 0A 00 00 00 00 00 1C 01 00 00 01 A6")

    @Test func stoppedFrame() throws {
        let status = try TreadmillStatus(frame: stopped)
        #expect(status.speedKmh == 0.0)
        #expect(status.inclinePercent == 0.0)
        #expect(status.elapsedSeconds == 0)
        #expect(status.heartRate == nil)
        #expect(!status.isRunning)
        #expect(status.raw == stopped)
    }

    @Test func runningFrame() throws {
        let status = try TreadmillStatus(frame: running)
        #expect(status.speedKmh == 4.0)
        #expect(status.inclinePercent == 3.0)
        #expect(status.elapsedSeconds == 28)
        #expect(status.heartRate == nil)
        #expect(status.isRunning)
    }

    @Test func inclineZeroIsDecodedWhileRunning() throws {
        var frame = running
        frame[2] = 0x03
        frame[3] = 0xE8  // 1000 -> 0.0 %
        frame[25] = DomyosChecksum.compute(frame.prefix(25))

        let status = try TreadmillStatus(frame: frame)
        #expect(abs(status.inclinePercent) < 0.0001)
    }

    @Test func heartRateIsExposedWhenPresent() throws {
        var frame = running
        frame[18] = 142
        frame[25] = DomyosChecksum.compute(frame.prefix(25))

        let status = try TreadmillStatus(frame: frame)
        #expect(status.heartRate == 142)
    }

    @Test func invalidLength() {
        #expect(throws: DomyosProtocolError.invalidLength(25)) {
            try TreadmillStatus(frame: Array(stopped.prefix(25)))
        }
    }

    @Test func invalidHeader() {
        var frame = stopped
        frame[1] = 0xBD
        frame[25] = DomyosChecksum.compute(frame.prefix(25))

        #expect(throws: DomyosProtocolError.invalidHeader([0xF0, 0xBD])) {
            try TreadmillStatus(frame: frame)
        }
    }

    @Test func invalidChecksum() {
        var frame = running
        frame[25] = 0x00

        #expect {
            try TreadmillStatus(frame: frame)
        } throws: { error in
            guard case .invalidChecksum = error as? DomyosProtocolError else { return false }
            return true
        }
    }
}
