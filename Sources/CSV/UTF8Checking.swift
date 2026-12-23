// Checking for well-formed UTF-8.

/// The outcome of checking the UTF-8 sequence that starts at one byte.
enum UTF8Check: Equatable {
    /// A well-formed sequence of this many bytes.
    case valid(Int)
    /// A well-formed prefix that runs past the end of the bytes.
    case incomplete
    /// Ill-formed.
    case invalid
}

/// Checks the sequence starting at `bytes[i]` against the well-formed byte
/// ranges of the Unicode standard (Table 3-7): no overlong forms, no
/// surrogates, and nothing above U+10FFFF.
func checkUTF8(_ bytes: [UInt8], at i: Int) -> UTF8Check {
    let length: Int
    var low: UInt8 = 0x80
    var high: UInt8 = 0xBF
    switch bytes[i] {
    case 0x00...0x7F: return .valid(1)
    case 0xC2...0xDF: length = 2
    case 0xE0: length = 3; low = 0xA0
    case 0xE1...0xEC, 0xEE...0xEF: length = 3
    case 0xED: length = 3; high = 0x9F
    case 0xF0: length = 4; low = 0x90
    case 0xF1...0xF3: length = 4
    case 0xF4: length = 4; high = 0x8F
    default: return .invalid
    }
    for j in 1..<length {
        guard i + j < bytes.count else { return .incomplete }
        guard bytes[i + j] >= low, bytes[i + j] <= high else { return .invalid }
        low = 0x80
        high = 0xBF
    }
    return .valid(length)
}

/// The number of Unicode scalars in a range of well-formed UTF-8.
func scalarCount(_ bytes: [UInt8], _ range: Range<Int>) -> Int {
    var count = 0
    for i in range where bytes[i] & 0xC0 != 0x80 { count += 1 }
    return count
}
