import Foundation

/// Dialect-driven CSV reader over UTF-8.
///
/// The input is decoded to Unicode scalars up front (it is validated as
/// UTF-8 by the caller), so the delimiter and quote may be any single
/// scalar, including multi-byte ones. Record ends are CRLF, LF or a bare
/// CR; a bare CR is an error in strict mode and a warning in lenient mode.
///
/// Positions in errors and warnings: 1-based line, 1-based column in
/// Unicode scalars, 0-based byte offset.
struct CSVParser {
    let scalars: [Unicode.Scalar]
    /// `byteOffset[i]` is the 0-based byte offset of `scalars[i]`.
    let byteOffset: [Int]
    let dialect: Dialect

    private let delimiter: Unicode.Scalar
    private let quote: Unicode.Scalar
    private let lenient: Bool

    private var i = 0
    private var line = 1
    private var lineStart = 0 // scalar index where the current line began
    private var rowStart = 0 // scalar index where the current row began
    private var rowLine = 1 // line number where the current row began
    private var rowLineStart = 0 // lineStart where the current row began

    /// Length of the input in bytes: the byte offset of end of input.
    let byteCount: Int

    init(scalars: [Unicode.Scalar], byteOffset: [Int], byteCount: Int, dialect: Dialect) {
        self.scalars = scalars
        self.byteOffset = byteOffset
        self.byteCount = byteCount
        self.dialect = dialect
        self.delimiter = dialect.delimiter
        self.quote = dialect.quote
        self.lenient = dialect.lenient
    }

    private var n: Int { scalars.count }

    // MARK: - Positions

    /// The 1-based column of the scalar at index `idx` on the current line.
    private func column(at idx: Int) -> Int {
        return idx - lineStart + 1
    }

    private func byteAt(_ idx: Int) -> Int {
        return idx < byteOffset.count ? byteOffset[idx] : byteOffset.last ?? 0
    }

    private func error(_ kind: CSVError.Kind, at idx: Int) -> CSVError {
        CSVError(kind: kind, line: line, column: column(at: idx), byteOffset: byteAt(idx))
    }

    private func warning(_ kind: CSVWarning.Kind, at idx: Int) -> CSVWarning {
        CSVWarning(kind: kind, line: line, column: column(at: idx), byteOffset: byteAt(idx))
    }

    /// A position built from a saved row-start snapshot (the live `line` and
    /// `lineStart` have advanced past the row by the time it is reported).
    private func position(at idx: Int, line: Int, lineStart: Int) -> (line: Int, column: Int, byteOffset: Int) {
        (line, idx - lineStart + 1, byteAt(idx))
    }

    /// The position at the end of the input (one past the last scalar).
    private var eofPosition: (line: Int, column: Int, byteOffset: Int) {
        (line, n - lineStart + 1, byteCount)
    }

    // MARK: - Field end

    private enum FieldEnd {
        /// The field ended at a delimiter, which the caller must consume.
        case fieldComplete
        /// The field ended at a record end (already consumed) or EOF.
        case recordComplete
    }

    // MARK: - Parsing

    /// Parses all rows, including the header row.
    ///
    /// - Precondition: the input is valid UTF-8 (checked by the caller).
    mutating func parseRows() throws -> [[String]] {
        return try parseRowsAndWarnings().rows
    }

    /// Parses all rows and returns them together with the warnings the
    /// lenient reader recorded.
    mutating func parseRowsAndWarnings() throws -> (rows: [[String]], warnings: [CSVWarning]) {
        var warnings: [CSVWarning] = []
        // BOM handling.
        if n >= 1, scalars[0] == "\u{FEFF}" {
            switch dialect.bom {
            case .reject:
                throw error(.byteOrderMark, at: 0)
            case .strip:
                i = 1
            case .stripWithWarning:
                warnings.append(warning(.byteOrderMark, at: 0))
                i = 1
            }
        }
        if i >= n { return ([], warnings) }
        var rows: [[String]] = []
        var row: [String] = []
        var headerCount: Int? = nil
        while true {
            let end = try parseField(into: &row, warnings: &warnings)
            switch end {
            case .fieldComplete:
                i += 1
            case .recordComplete:
                if let hc = headerCount, row.count != hc {
                    let p = position(at: rowStart, line: rowLine, lineStart: rowLineStart)
                    if lenient {
                        warnings.append(CSVWarning(kind: .raggedRow, line: p.line, column: p.column, byteOffset: p.byteOffset))
                    } else {
                        throw CSVError(kind: .raggedRow, line: p.line, column: p.column, byteOffset: p.byteOffset)
                    }
                }
                if headerCount == nil { headerCount = row.count }
                rows.append(row)
                row = []
                rowStart = i
                rowLine = line
                rowLineStart = lineStart
                if i >= n { return (rows, warnings) }
            }
        }
    }

    private mutating func parseField(into row: inout [String], warnings: inout [CSVWarning]) throws -> FieldEnd {
        if i < n, scalars[i] == quote {
            return try parseQuotedField(into: &row, warnings: &warnings)
        }
        return try parseUnquotedField(into: &row, warnings: &warnings)
    }

    private mutating func parseUnquotedField(into row: inout [String], warnings: inout [CSVWarning]) throws -> FieldEnd {
        var field = ""
        while i < n {
            let s = scalars[i]
            if s == delimiter {
                row.append(trimmed(field))
                return .fieldComplete
            }
            if s == quote {
                if lenient {
                    warnings.append(warning(.quoteInUnquotedField, at: i))
                    field.unicodeScalars.append(s)
                    i += 1
                    continue
                }
                throw error(.quoteInUnquotedField, at: i)
            }
            if s == "\n" {
                row.append(trimmed(field))
                consumeLF()
                return .recordComplete
            }
            if s == "\r" {
                if i + 1 < n, scalars[i + 1] == "\n" {
                    row.append(trimmed(field))
                    consumeCRLF()
                    return .recordComplete
                }
                if dialect.recordEnd == .cr {
                    row.append(trimmed(field))
                    consumeCR()
                    return .recordComplete
                }
                if lenient {
                    warnings.append(warning(.bareCarriageReturn, at: i))
                    row.append(trimmed(field))
                    consumeCR()
                    return .recordComplete
                }
                throw error(.bareCarriageReturn, at: i)
            }
            field.unicodeScalars.append(s)
            i += 1
        }
        row.append(trimmed(field))
        return .recordComplete
    }

    private mutating func parseQuotedField(into row: inout [String], warnings: inout [CSVWarning]) throws -> FieldEnd {
        var field = ""
        i += 1 // opening quote
        var closed = false
        while i < n {
            let s = scalars[i]
            if s == quote {
                i += 1
                if i < n, scalars[i] == quote {
                    field.unicodeScalars.append(quote)
                    i += 1
                } else {
                    closed = true
                    break // closing quote consumed
                }
            } else if s == "\n" {
                field.unicodeScalars.append(s)
                consumeLF()
            } else if s == "\r" {
                if i + 1 < n, scalars[i + 1] == "\n" {
                    field.unicodeScalars.append("\r")
                    field.unicodeScalars.append("\n")
                    consumeCRLF()
                } else {
                    // A bare CR inside a quoted field is data, not a record
                    // separator: the field is quoted precisely because it
                    // contains a line break.
                    field.unicodeScalars.append("\r")
                    consumeCR()
                }
            } else {
                field.unicodeScalars.append(s)
                i += 1
            }
        }
        if !closed {
            // Reached EOF without a closing quote.
            let p = eofPosition
            if lenient {
                warnings.append(CSVWarning(kind: .unclosedQuote, line: p.line, column: p.column, byteOffset: p.byteOffset))
                row.append(field)
                return .recordComplete
            }
            throw CSVError(kind: .unclosedQuote, line: p.line, column: p.column, byteOffset: p.byteOffset)
        }
        // `i` now points at the first scalar after the closing quote.
        return try finishField(afterClosingQuote: field, into: &row, warnings: &warnings)
    }

    /// Handles whatever follows a quoted field's closing quote: a delimiter,
    /// a record end, or (in lenient mode) more text, which is kept as content.
    private mutating func finishField(afterClosingQuote field: String, into row: inout [String], warnings: inout [CSVWarning]) throws -> FieldEnd {
        if i >= n {
            row.append(field)
            return .recordComplete
        }
        let s = scalars[i]
        if s == delimiter {
            row.append(field)
            return .fieldComplete
        }
        if s == "\n" {
            row.append(field)
            consumeLF()
            return .recordComplete
        }
        if s == "\r" {
            if i + 1 < n, scalars[i + 1] == "\n" {
                row.append(field)
                consumeCRLF()
                return .recordComplete
            }
            if dialect.recordEnd == .cr {
                row.append(field)
                consumeCR()
                return .recordComplete
            }
            if lenient {
                warnings.append(warning(.bareCarriageReturn, at: i))
                row.append(field)
                consumeCR()
                return .recordComplete
            }
            throw error(.bareCarriageReturn, at: i)
        }
        // Some other scalar: text after the closing quote.
        if lenient {
            warnings.append(warning(.textAfterClosingQuote, at: i))
            var f = field
            while i < n {
                let t = scalars[i]
                if t == delimiter {
                    row.append(f)
                    return .fieldComplete
                }
                if t == "\n" {
                    row.append(f)
                    consumeLF()
                    return .recordComplete
                }
                if t == "\r" {
                    if i + 1 < n, scalars[i + 1] == "\n" {
                        row.append(f)
                        consumeCRLF()
                        return .recordComplete
                    }
                    warnings.append(warning(.bareCarriageReturn, at: i))
                    row.append(f)
                    consumeCR()
                    return .recordComplete
                }
                f.unicodeScalars.append(t)
                i += 1
            }
            row.append(f)
            return .recordComplete
        }
        throw error(.textAfterClosingQuote, at: i)
    }

    private func trimmed(_ f: String) -> String {
        guard dialect.trim else { return f }
        let scalars = Array(f.unicodeScalars)
        var lo = 0
        var hi = scalars.count
        while lo < hi, isTrimSpace(scalars[lo]) { lo += 1 }
        while hi > lo, isTrimSpace(scalars[hi - 1]) { hi -= 1 }
        guard lo < hi else { return "" }
        return String(String.UnicodeScalarView(scalars[lo..<hi]))
    }

    private func isTrimSpace(_ s: Unicode.Scalar) -> Bool {
        s == " " || s == "\t"
    }

    private mutating func consumeLF() {
        i += 1
        line += 1
        lineStart = i
    }

    private mutating func consumeCRLF() {
        i += 2
        line += 1
        lineStart = i
    }

    private mutating func consumeCR() {
        i += 1
        line += 1
        lineStart = i
    }
}
