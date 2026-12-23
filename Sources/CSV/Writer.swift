import Foundation

extension CSV {
    /// Writes a table (header plus data rows) to CSV bytes using the given
    /// dialect. A field is quoted when it contains the delimiter, the quote
    /// character, or a line break (CR or LF), when it is empty and alone in
    /// its row (a blank line, which some readers skip), when it starts with a
    /// byte order mark (U+FEFF, which a reader would otherwise strip), when the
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
    /// The strict reader accepts the output for the same dialect, so
    /// `read(write(table)) == table` for any table whose rows all have as many
    /// fields as its header, and at least one. The dialect must be a valid one
    /// (see `Dialect`): this function can't report that it isn't.
    public static func write(
        header: [String],
        rows: [[String]],
        dialect: Dialect = Dialect(),
        alwaysQuote: Bool = false
    ) -> Data {
        // Precompute the fixed byte sequences once, outside the row loop.
        let delimiter = Array(String(dialect.delimiter).utf8)
        let quote = Array(String(dialect.quote).utf8)
        let recordEnd = recordEndBytes(dialect.recordEnd)
        var out: [UInt8] = []

        func append(_ row: [String]) {
            for (j, field) in row.enumerated() {
                if j > 0 { out.append(contentsOf: delimiter) }
                // A lone empty field would be a blank line, which many other
                // readers skip.
                if alwaysQuote || (field.isEmpty && row.count == 1) || needsQuoting(field, dialect: dialect) {
                    out.append(contentsOf: quote)
                    if field.unicodeScalars.contains(dialect.quote) {
                        for scalar in field.unicodeScalars {
                            if scalar == dialect.quote { out.append(contentsOf: quote) }
                            out.append(contentsOf: UTF8.encode(scalar)!)
                        }
                    } else {
                        out.append(contentsOf: field.utf8)
                    }
                    out.append(contentsOf: quote)
                } else {
                    out.append(contentsOf: field.utf8)
                }
            }
            out.append(contentsOf: recordEnd)
        }

        if !header.isEmpty { append(header) }
        for row in rows { append(row) }
        return Data(out)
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
        if dialect.delimiter.isASCII, dialect.quote.isASCII {
            let delimiter = UInt8(dialect.delimiter.value)
            let quote = UInt8(dialect.quote.value)
            for byte in field.utf8 where byte == delimiter || byte == quote || byte == 0x0A || byte == 0x0D {
                return true
            }
        } else {
            for scalar in scalars
            where scalar == dialect.delimiter || scalar == dialect.quote || scalar == "\n" || scalar == "\r" {
                return true
            }
        }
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
