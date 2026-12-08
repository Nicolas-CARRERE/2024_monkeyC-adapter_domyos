func bytes(_ string: String) -> [UInt8] {
    string
        .split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "\n" || $0 == "\t" })
        .map { UInt8($0, radix: 16)! }
}
