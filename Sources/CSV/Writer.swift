import Foundation

extension CSV {
    /// Writes a table (header plus data rows) to CSV bytes using the given
    /// dialect. A field is quoted when it contains the delimiter, the quote
    /// character, or a line break (CR or LF), or when `alwaysQuote` is set.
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
        var scalars: [Unicode.Scalar] = []
        for row in allRows {
            for (j, field) in row.enumerated() {
                if j > 0 { scalars.append(dialect.delimiter) }
                if alwaysQuote || needsQuoting(field, dialect: dialect) {
                    scalars.append(dialect.quote)
                    for s in field.unicodeScalars {
                        if s == dialect.quote { scalars.append(dialect.quote) }
                        scalars.append(s)
                    }
                    scalars.append(dialect.quote)
                } else {
                    scalars.append(contentsOf: field.unicodeScalars)
                }
            }
            scalars.append(contentsOf: recordEndScalars(dialect.recordEnd))
        }
        var text = ""
        text.unicodeScalars.append(contentsOf: scalars)
        return Data(text.utf8)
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
    /// contains the delimiter, the quote character, or a line break.
    private static func needsQuoting(_ field: String, dialect: Dialect) -> Bool {
        let scalars = field.unicodeScalars
        if scalars.contains(dialect.delimiter) { return true }
        if scalars.contains(dialect.quote) { return true }
        if scalars.contains("\n") { return true }
        if scalars.contains("\r") { return true }
        return false
    }

    private static func recordEndScalars(_ re: Dialect.RecordEnd) -> [Unicode.Scalar] {
        switch re {
        case .crlf: return ["\r", "\n"]
        case .lf: return ["\n"]
        case .cr: return ["\r"]
        }
    }
}
