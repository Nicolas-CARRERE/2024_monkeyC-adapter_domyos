import Testing

@testable import DomyosProtocol

@Suite("Checksum")
struct ChecksumTests {
    @Test func capturedStatusFramesHaveValidChecksums() {
        let stopped = bytes("F0 BC 00 00 00 64 00 00 00 3C 00 00 00 00 0A 00 00 00 00 00 00 01 00 00 01 58")
        let running = bytes("F0 BC 04 06 00 64 00 28 00 3C 00 00 00 00 0A 00 00 00 00 00 1C 01 00 00 01 A6")

        #expect(DomyosChecksum.isValid(stopped))
        #expect(DomyosChecksum.isValid(running))
        #expect(DomyosChecksum.compute(stopped.dropLast()) == 0x58)
        #expect(DomyosChecksum.compute(running.dropLast()) == 0xA6)
    }

    @Test func capturedInitResponsesHaveValidChecksums() {
        let frames = [
            "F0 D8 01 C9",
            "F0 D9 00 05 40 00 01 0F",
            "F0 B3 01 06 00 00 AA",
            "F0 B4 13 29 00 1A 91 00 00 00 00 00 8B",
            "F0 B5 00 DB 00 00 80",
            "F0 BB 05 6D 00 00 00 1D",
            "F0 D4 03 C7",
        ]

        for frame in frames {
            #expect(DomyosChecksum.isValid(bytes(frame)), "\(frame)")
        }
    }

    @Test func corruptFrameIsRejected() {
        var frame = bytes("F0 BC 04 06 00 64 00 28 00 3C 00 00 00 00 0A 00 00 00 00 00 1C 01 00 00 01 A6")
        frame[7] = 0x29
        #expect(!DomyosChecksum.isValid(frame))
    }
}
