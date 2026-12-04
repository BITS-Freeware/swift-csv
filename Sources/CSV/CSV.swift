import Foundation

/// The `CSV` library entry point.
public enum CSV {
    /// The result of a parse: the rows plus the warnings a lenient reader
    /// recorded. In strict mode `warnings` holds at most the byte order mark
    /// warning that `BOMHandling.stripWithWarning` asks for.
    public struct ParseResult: Sendable {
        /// The parsed rows, including the header row.
        public let rows: [[String]]
        /// Warnings recorded by the lenient reader (empty in strict mode).
        public let warnings: [CSVWarning]
    }

    /// Parses `data` (UTF-8) as CSV with the given dialect and returns the
    /// rows as arrays of fields, including the header row.
    ///
    /// Strict mode (the default): RFC 4180 plus LF record ends. Every
    /// deviation is an error carrying line, column and byte offset. In
    /// lenient mode the common malformations are accepted and reported as
    /// warnings (see `parseWithWarnings`).
    public static func parse(
        _ data: Data,
        dialect: Dialect = Dialect()
    ) throws -> [[String]] {
        try parseWithWarnings(data, dialect: dialect).rows
    }

    /// Parses `text` as CSV. The string is encoded to UTF-8 first, so the
    /// byte offsets in errors are offsets into that encoding.
    public static func parse(
        _ text: String,
        dialect: Dialect = Dialect()
    ) throws -> [[String]] {
        try parseWithWarnings(text, dialect: dialect).rows
    }

    /// Parses `data` (UTF-8) as CSV and returns the rows together with the
    /// warnings a lenient reader recorded.
    public static func parseWithWarnings(
        _ data: Data,
        dialect: Dialect = Dialect()
    ) throws -> ParseResult {
        try parseBytes(Array(data), dialect: dialect)
    }

    /// Parses `text` as CSV and returns the rows together with the warnings
    /// a lenient reader recorded.
    public static func parseWithWarnings(
        _ text: String,
        dialect: Dialect = Dialect()
    ) throws -> ParseResult {
        try parseBytes(Array(text.utf8), dialect: dialect)
    }

    private static func parseBytes(_ bytes: [UInt8], dialect: Dialect) throws -> ParseResult {
        guard isValidUTF8(bytes) else {
            throw CSVError(kind: .invalidUTF8)
        }
        if let message = dialect.validate() {
            throw CSVError(kind: .invalidDialect, message: message)
        }
        let (scalars, byteOffset) = decodeScalars(bytes)
        var parser = CSVParser(scalars: scalars, byteOffset: byteOffset, byteCount: bytes.count, dialect: dialect)
        let (rows, warnings) = try parser.parseRowsAndWarnings()
        return ParseResult(rows: rows, warnings: warnings)
    }

    /// Decodes valid UTF-8 bytes into scalars, recording the 0-based byte
    /// offset of each scalar.
    static func decodeScalars(_ bytes: [UInt8]) -> (scalars: [Unicode.Scalar], byteOffset: [Int]) {
        var scalars: [Unicode.Scalar] = []
        var offsets: [Int] = []
        var i = 0
        let n = bytes.count
        while i < n {
            offsets.append(i)
            let b = bytes[i]
            let len: Int
            switch b {
            case 0x00...0x7F: len = 1
            case 0xC2...0xDF: len = 2
            case 0xE0...0xEF: len = 3
            case 0xF0...0xF4: len = 4
            default: len = 1 // unreachable: input is validated UTF-8
            }
            var value = UInt32(b)
            switch len {
            case 1: value = UInt32(b)
            case 2: value = (UInt32(b & 0x1F) << 6) | UInt32(bytes[i + 1] & 0x3F)
            case 3: value = (UInt32(b & 0x0F) << 12) | (UInt32(bytes[i + 1] & 0x3F) << 6) | UInt32(bytes[i + 2] & 0x3F)
            default: value = (UInt32(b & 0x07) << 18) | (UInt32(bytes[i + 1] & 0x3F) << 12)
                | (UInt32(bytes[i + 2] & 0x3F) << 6) | UInt32(bytes[i + 3] & 0x3F)
            }
            if let s = Unicode.Scalar(value) {
                scalars.append(s)
            }
            i += len
        }
        return (scalars, offsets)
    }

    /// Returns true when `bytes` is well-formed UTF-8 (RFC 3629): no
    /// overlong forms, no surrogates, nothing above U+10FFFF, no truncated
    /// sequence at the end.
    static func isValidUTF8(_ bytes: [UInt8]) -> Bool {
        var i = 0
        while i < bytes.count {
            guard case .valid(let len) = checkUTF8(bytes, at: i) else { return false }
            i += len
        }
        return true
    }

    /// The outcome of checking the UTF-8 sequence that starts at one byte.
    enum UTF8Check: Equatable {
        /// A well-formed sequence of this many bytes.
        case valid(Int)
        /// A well-formed prefix that runs past the end of the bytes.
        case incomplete
        /// Ill-formed.
        case invalid
    }

    /// Checks the sequence starting at `bytes[i]` against the well-formed
    /// byte ranges of the Unicode standard (Table 3-7).
    static func checkUTF8(_ bytes: [UInt8], at i: Int) -> UTF8Check {
        let lead = bytes[i]
        let len: Int
        var lo: UInt8 = 0x80
        var hi: UInt8 = 0xBF
        switch lead {
        case 0x00...0x7F: return .valid(1)
        case 0xC2...0xDF: len = 2
        case 0xE0: len = 3; lo = 0xA0
        case 0xE1...0xEC, 0xEE...0xEF: len = 3
        case 0xED: len = 3; hi = 0x9F
        case 0xF0: len = 4; lo = 0x90
        case 0xF1...0xF3: len = 4
        case 0xF4: len = 4; hi = 0x8F
        default: return .invalid
        }
        for j in 1..<len {
            guard i + j < bytes.count else { return .incomplete }
            let b = bytes[i + j]
            let (l, h): (UInt8, UInt8) = j == 1 ? (lo, hi) : (0x80, 0xBF)
            guard b >= l, b <= h else { return .invalid }
        }
        return .valid(len)
    }
}
