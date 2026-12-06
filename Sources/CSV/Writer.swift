import Foundation

extension CSV {
    /// Writes a table (header plus data rows) to CSV bytes using the given
    /// dialect. A field is quoted when it contains the delimiter, the quote
    /// character, or a line break (CR or LF), when it starts with a byte
    /// order mark (U+FEFF, which a reader would otherwise strip), when the
    /// dialect trims and the field has leading or trailing space or tab, or
    /// when `alwaysQuote` is set.
    /// Quotes inside a quoted field are doubled. The dialect's record end is
    /// written after every row, including the last.
    ///
    /// Writing the record end after the last row (rather than only between
    /// rows) is what makes `read(write(table)) == table` hold for *every*
    /// table: a final row of all-empty fields would otherwise produce no
    /// bytes at all and be lost. A trailing record end at EOF is not parsed
    /// as a spurious empty row.
    ///
    /// The output is always accepted by the strict reader for the same
    /// dialect, so `read(write(table)) == table` for any table.
    public static func write(
        header: [String],
        rows: [[String]],
        dialect: Dialect = Dialect(),
        alwaysQuote: Bool = false
    ) -> Data {
        let allRows = header.isEmpty ? rows : [header] + rows
        // Precompute the fixed byte sequences once, outside the row loop.
        let delimBytes = Array(String(dialect.delimiter).utf8)
        let quoteBytes = Array(String(dialect.quote).utf8)
        let recordEndBytes = recordEndBytes(dialect.recordEnd)
        var out = Data()
        for row in allRows {
            for (j, field) in row.enumerated() {
                if j > 0 { out.append(contentsOf: delimBytes) }
                if alwaysQuote || needsQuoting(field, dialect: dialect) {
                    out.append(contentsOf: quoteBytes)
                    for s in field.unicodeScalars {
                        if s == dialect.quote { out.append(contentsOf: quoteBytes) }
                        out.append(contentsOf: Array(String(s).utf8))
                    }
                    out.append(contentsOf: quoteBytes)
                } else {
                    out.append(contentsOf: field.utf8)
                }
            }
            out.append(contentsOf: recordEndBytes)
        }
        return out
    }

    /// Writes a parsed table back to CSV bytes.
    public static func write(
        _ table: Table,
        dialect: Dialect = Dialect(),
        alwaysQuote: Bool = false
    ) -> Data {
        write(
            header: table.header,
            rows: table.rows.map { $0.fields },
            dialect: dialect,
            alwaysQuote: alwaysQuote
        )
    }

    /// Whether a field must be quoted to survive a strict round-trip: it
    /// contains the delimiter, the quote character, or a line break, starts
    /// with U+FEFF, or (with `trim`) has leading or trailing space or tab.
    private static func needsQuoting(_ field: String, dialect: Dialect) -> Bool {
        let scalars = field.unicodeScalars
        if scalars.contains(dialect.delimiter) { return true }
        if scalars.contains(dialect.quote) { return true }
        if scalars.contains("\n") { return true }
        if scalars.contains("\r") { return true }
        // A leading BOM would be read as a byte order mark, not content.
        if scalars.first == "\u{FEFF}" { return true }
        // A trimming reader would drop leading and trailing space or tab.
        if dialect.trim {
            if let first = scalars.first, first == " " || first == "\t" { return true }
            if let last = scalars.last, last == " " || last == "\t" { return true }
        }
        return false
    }

    private static func recordEndBytes(_ re: Dialect.RecordEnd) -> [UInt8] {
        switch re {
        case .crlf: return [0x0D, 0x0A]
        case .lf: return [0x0A]
        case .cr: return [0x0D]
        }
    }
}
