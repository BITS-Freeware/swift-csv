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
    /// deviation is an error carrying line, column, and byte offset. In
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
        let (rows, _, warnings) = try parseRows(bytes, dialect: dialect)
        return ParseResult(rows: rows, warnings: warnings)
    }

    /// Parses the whole input. `lines` holds the line that each row starts on.
    static func parseRows(
        _ bytes: [UInt8],
        dialect: Dialect
    ) throws -> (rows: [[String]], lines: [Int], warnings: [CSVWarning]) {
        var rows: [[String]] = []
        let parser = CSVStreamParser(dialect: dialect, rowLimit: nil) { rows.append($0) }
        let lines = parser.parseAll(bytes)
        if let error = parser.error { throw error }
        return (rows, lines, parser.warnings)
    }
}
