import Foundation

/// The `CSV` library entry point.
public enum CSV {
    /// Parses `data` (UTF-8) as CSV with the given dialect and returns the
    /// rows as arrays of fields, including the header row.
    ///
    /// Strict mode (the default): RFC 4180 plus LF record ends. Every
    /// deviation is an error carrying line, column and byte offset.
    public static func parse(
        _ data: Data,
        dialect: Dialect = Dialect()
    ) throws -> [[String]] {
        try parseBytes(Array(data))
    }

    /// Parses `text` as CSV. The string is encoded to UTF-8 first, so the
    /// byte offsets in errors are offsets into that encoding.
    public static func parse(
        _ text: String,
        dialect: Dialect = Dialect()
    ) throws -> [[String]] {
        try parseBytes(Array(text.utf8))
    }

    private static func parseBytes(_ bytes: [UInt8]) throws -> [[String]] {
        guard isValidUTF8(bytes) else {
            throw CSVError(kind: .invalidUTF8)
        }
        var parser = StrictParser(bytes: bytes)
        return try parser.parseRows()
    }

    /// Returns true when `bytes` is a well-formed UTF-8 sequence.
    static func isValidUTF8(_ bytes: [UInt8]) -> Bool {
        var i = 0
        let n = bytes.count
        while i < n {
            let b = bytes[i]
            let len: Int
            switch b {
            case 0x00...0x7F: len = 1
            case 0xC2...0xDF: len = 2
            case 0xE0...0xEF: len = 3
            case 0xF0...0xF4: len = 4
            default: return false
            }
            guard i + len <= n else { return false }
            for j in 1..<len where bytes[i + j] & 0xC0 != 0x80 {
                return false
            }
            i += len
        }
        return true
    }
}
