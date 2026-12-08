import Testing

@testable import DomyosProtocol

@Suite("Frame assembler")
struct FrameAssemblerTests {
    let status = bytes("F0 BC 04 06 00 64 00 28 00 3C 00 00 00 00 0A 00 00 00 00 00 1C 01 00 00 01 A6")

    @Test func wholeStatusFrame() {
        var assembler = DomyosFrameAssembler()
        #expect(assembler.append(status) == [status])
        #expect(assembler.bufferedByteCount == 0)
    }

    @Test func splitStatusFrame() {
        var assembler = DomyosFrameAssembler()
        #expect(assembler.append(Array(status.prefix(20))).isEmpty)
        #expect(assembler.append(Array(status.suffix(6))) == [status])
        #expect(assembler.bufferedByteCount == 0)
    }

    @Test func noiseBeforeFrameIsDiscarded() {
        var assembler = DomyosFrameAssembler()
        #expect(assembler.append(bytes("00 11") + status) == [status])
    }

    @Test func partialFrameWaitsForRemainder() {
        var assembler = DomyosFrameAssembler()
        #expect(assembler.append(Array(status.prefix(10))).isEmpty)
        #expect(assembler.bufferedByteCount == 10)
        #expect(assembler.append(Array(status.dropFirst(10))) == [status])
    }

    @Test func echoFramesAreConsumedThenStatusIsParsed() {
        let displayEcho = bytes("F0 DB 02 00 08 FF FF FF FF FF FF FF FF FF FF FF FF FF 01 00 00 01 FF FF FF FF C6")
        let speedEcho = bytes("F0 BD FF FF 00 28 FF FF FF FF FF FF FF 00 1E FF FF FF FF FF FF FF E3")

        var assembler = DomyosFrameAssembler()
        #expect(assembler.append(displayEcho + speedEcho + status) == [displayEcho, speedEcho, status])
    }

    @Test func unknownFrameTypeResynchronises() {
        var assembler = DomyosFrameAssembler()
        #expect(assembler.append(bytes("F0 99 01 02 03") + status) == [status])
    }
}
