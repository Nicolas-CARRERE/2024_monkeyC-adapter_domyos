import Testing

@testable import DomyosProtocol

@Suite("Commands")
struct CommandTests {
    @Test func baseInitMatchesCapture() {
        #expect(
            DomyosCommand.baseInit == [
                bytes("F0 C8 01 B9"),
                bytes("F0 C9 B9"),
                bytes("F0 A3 93"),
                bytes("F0 A4 94"),
                bytes("F0 A5 95"),
                bytes("F0 AB 9B"),
                bytes("F0 C4 03 B7"),
            ])
    }

    @Test func forceSpeedInclineMatchesCapture() {
        let frame = DomyosCommand.forceSpeedIncline(speedKmh: 4.0, inclinePercent: 3.0)
        #expect(frame == bytes("F0 AD FF FF 00 28 FF FF FF FF FF FF FF 00 1E FF FF FF FF FF FF FF D3"))
        #expect(DomyosChecksum.isValid(frame))
    }

    @Test func forceSpeedInclineClampsValues() {
        let frame = DomyosCommand.forceSpeedIncline(speedKmh: -5, inclinePercent: 40)
        #expect(frame[4] == 0x00)
        #expect(frame[5] == 0x00)
        #expect(frame[13] == 0x01)
        #expect(frame[14] == 0x2C)  // 30.0 %
        #expect(DomyosChecksum.isValid(frame))
    }

    @Test func stopAndNoOp() {
        #expect(DomyosCommand.stop == bytes("F0 C8 00 B8"))
        #expect(DomyosCommand.noOp == bytes("F0 AC 9C"))
        #expect(DomyosChecksum.isValid(DomyosCommand.stop))
        #expect(DomyosChecksum.isValid(DomyosCommand.noOp))
    }

    @Test func startSequenceFramesAreValid() {
        let sequence = DomyosCommand.startSequence(speedKmh: 4.0, inclinePercent: 3.0)
        #expect(sequence.map(\.count) == [23, 27, 23, 27, 23])
        for frame in sequence {
            #expect(DomyosChecksum.isValid(frame))
        }
    }

    @Test func startChunksPreserveBytesAndOrder() {
        let sequence = DomyosCommand.startSequence(speedKmh: 4.0, inclinePercent: 3.0)
        let chunks = DomyosCommand.startChunks(speedKmh: 4.0, inclinePercent: 3.0)

        #expect(chunks.map(\.count) == [20, 3, 20, 7, 20, 3, 20, 7, 20, 3])
        #expect(chunks.flatMap { $0 } == sequence.flatMap { $0 })
    }

    @Test func chunksRejectsZeroSize() {
        #expect(DomyosCommand.chunks(bytes("F0 AC 9C"), maxSize: 0).isEmpty)
    }
}
