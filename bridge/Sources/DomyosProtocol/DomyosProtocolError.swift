import Foundation

public enum DomyosProtocolError: Error, Equatable, CustomStringConvertible {
    case invalidLength(Int)
    case invalidHeader([UInt8])
    case invalidChecksum(expected: UInt8, actual: UInt8)

    public var description: String {
        switch self {
        case .invalidLength(let length):
            return "invalid frame length: \(length)"
        case .invalidHeader(let bytes):
            return "invalid frame header: \(bytes.map { String(format: "%02X", Int($0)) }.joined(separator: " "))"
        case .invalidChecksum(let expected, let actual):
            return String(format: "invalid checksum: expected %02X, got %02X", Int(expected), Int(actual))
        }
    }
}
