/// Reassembles Domyos byte streams into protocol frames.
///
/// A 26-byte status frame can arrive whole or split as 20 + 6 bytes. The
/// assembler also consumes the console echo frames so that a stream of
/// notifications stays aligned.
public struct DomyosFrameAssembler: Sendable {
    private var buffer: [UInt8] = []

    public init() {}

    public var bufferedByteCount: Int { buffer.count }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: true)
    }

    public mutating func append(_ bytes: [UInt8]) -> [[UInt8]] {
        buffer.append(contentsOf: bytes)
        var frames: [[UInt8]] = []

        while buffer.count >= 2 {
            guard buffer[0] == 0xF0 else {
                buffer.removeFirst()
                continue
            }
            guard let length = Self.frameLengths[buffer[1]] else {
                // Unknown frame type: drop one byte and try to resynchronise.
                buffer.removeFirst()
                continue
            }
            guard buffer.count >= length else { break }

            frames.append(Array(buffer.prefix(length)))
            buffer.removeFirst(length)
        }

        return frames
    }

    private static let frameLengths: [UInt8: Int] = [
        0xBC: 26,  // status
        0xDB: 27,  // display echo
        0xBD: 23,  // speed/incline echo
        0xD8: 4,
        0xD9: 8,
        0xB3: 7,
        0xB4: 13,
        0xB5: 7,
        0xBB: 8,
        0xD4: 4,
    ]
}
