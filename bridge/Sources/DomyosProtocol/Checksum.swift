public enum DomyosChecksum {
    /// 8-bit additive checksum used by the Domyos-TC console.
    public static func compute<S: Sequence>(_ bytes: S) -> UInt8 where S.Element == UInt8 {
        bytes.reduce(UInt8(0)) { $0 &+ $1 }
    }

    /// Validates a frame whose last byte is the additive checksum.
    public static func isValid(_ frame: [UInt8]) -> Bool {
        guard let last = frame.last else { return false }
        return compute(frame.dropLast()) == last
    }
}
