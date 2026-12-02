import Foundation

/// Strict RFC 4180 reader over UTF-8 bytes.
///
/// Records end with CRLF or LF; a bare CR is an error (decision 0001).
/// A BOM at the start of the input is an error (decision 0001).
/// Fields are quoted or unquoted; quoted fields may contain the delimiter,
/// CR, LF and CRLF, and double a quote to embed one.
///
/// Positions in errors: 1-based line, 1-based column in Unicode scalars,
/// 0-based byte offset.
struct StrictParser {
    let bytes: [UInt8]
    let delimiter: UInt8
    let quote: UInt8

    private var i = 0
    private var line = 1
    private var lineStartByte = 0

    init(bytes: [UInt8], delimiter: UInt8 = 0x2C, quote: UInt8 = 0x22) {
        self.bytes = bytes
        self.delimiter = delimiter
        self.quote = quote
    }

    private var n: Int { bytes.count }

    // MARK: - Positions

    /// The 1-based column of the scalar starting at byte `offset` on the
    /// current line. The input is valid UTF-8, so the slice decodes.
    private func column(at offset: Int) -> Int {
        var count = 0
        var j = lineStartByte
        while j < offset {
            j += Self.scalarLength(bytes[j])
            count += 1
        }
        return count + 1
    }

    private func error(_ kind: CSVError.Kind, at offset: Int) -> CSVError {
        CSVError(kind: kind, line: line, column: column(at: offset), byteOffset: offset)
    }

    /// Number of bytes in the UTF-8 scalar starting at `b`.
    static func scalarLength(_ b: UInt8) -> Int {
        switch b {
        case 0x00...0x7F: return 1
        case 0xC2...0xDF: return 2
        case 0xE0...0xEF: return 3
        case 0xF0...0xF4: return 4
        default: return 1
        }
    }

    /// Decodes the UTF-8 scalar starting at byte `offset`.
    /// Only called on input already validated as UTF-8.
    private func scalar(at offset: Int) -> Unicode.Scalar {
        let b = bytes[offset]
        switch Self.scalarLength(b) {
        case 1:
            return makeScalar(UInt32(b))
        case 2:
            let c = bytes[offset + 1]
            return makeScalar(UInt32(b & 0x1F) << 6 | UInt32(c & 0x3F))
        case 3:
            let c = bytes[offset + 1]
            let d = bytes[offset + 2]
            return makeScalar(UInt32(b & 0x0F) << 12 | UInt32(c & 0x3F) << 6 | UInt32(d & 0x3F))
        default:
            let c = bytes[offset + 1]
            let d = bytes[offset + 2]
            let e = bytes[offset + 3]
            return makeScalar(UInt32(b & 0x07) << 18 | UInt32(c & 0x3F) << 12
                | UInt32(d & 0x3F) << 6 | UInt32(e & 0x3F))
        }
    }

    /// The input is validated as UTF-8 before parsing, so the value is
    /// always a valid scalar.
    private func makeScalar(_ v: UInt32) -> Unicode.Scalar {
        guard let s = Unicode.Scalar(v) else {
            preconditionFailure("invalid UTF-8 input reached the parser")
        }
        return s
    }

    // MARK: - Field state

    private enum FieldEnd {
        /// The field ended at a delimiter, which the caller must consume.
        case fieldComplete
        /// The field ended at a record end (already consumed) or EOF.
        case recordComplete
    }

    // MARK: - Parsing

    /// Parses all rows, including the header row.
    ///
    /// - Precondition: `bytes` is valid UTF-8 (checked by the caller).
    mutating func parseRows() throws -> [[String]] {
        if n == 0 { return [] }
        if n >= 3, bytes[0] == 0xEF, bytes[1] == 0xBB, bytes[2] == 0xBF {
            throw error(.byteOrderMark, at: 0)
        }
        var rows: [[String]] = []
        var row: [String] = []
        while true {
            let end = try parseField(into: &row)
            switch end {
            case .fieldComplete:
                i += 1
            case .recordComplete:
                rows.append(row)
                row = []
                if i >= n { return rows }
            }
        }
    }

    private mutating func parseField(into row: inout [String]) throws -> FieldEnd {
        if i < n, bytes[i] == quote {
            return try parseQuotedField(into: &row)
        }
        return try parseUnquotedField(into: &row)
    }

    private mutating func parseUnquotedField(into row: inout [String]) throws -> FieldEnd {
        var field = ""
        while i < n {
            let b = bytes[i]
            if b == delimiter {
                row.append(field)
                return .fieldComplete
            }
            if b == quote {
                throw error(.quoteInUnquotedField, at: i)
            }
            if b == 0x0A {
                row.append(field)
                consumeLF()
                return .recordComplete
            }
            if b == 0x0D {
                if i + 1 < n, bytes[i + 1] == 0x0A {
                    row.append(field)
                    consumeCRLF()
                    return .recordComplete
                }
                throw error(.bareCarriageReturn, at: i)
            }
            field.unicodeScalars.append(scalar(at: i))
            i += Self.scalarLength(b)
        }
        row.append(field)
        return .recordComplete
    }

    private mutating func parseQuotedField(into row: inout [String]) throws -> FieldEnd {
        var field = ""
        i += 1 // opening quote
        while true {
            if i >= n {
                throw error(.unclosedQuote, at: n)
            }
            let b = bytes[i]
            if b == quote {
                i += 1
                if i < n, bytes[i] == quote {
                    field.unicodeScalars.append(makeScalar(UInt32(quote)))
                    i += 1
                } else {
                    break // closing quote consumed
                }
            } else if b == 0x0A {
                field.unicodeScalars.append(makeScalar(0x0A))
                consumeLF()
            } else if b == 0x0D {
                if i + 1 < n, bytes[i + 1] == 0x0A {
                    field.unicodeScalars.append(makeScalar(0x0D))
                    field.unicodeScalars.append(makeScalar(0x0A))
                    consumeCRLF()
                } else {
                    throw error(.bareCarriageReturn, at: i)
                }
            } else {
                field.unicodeScalars.append(scalar(at: i))
                i += Self.scalarLength(b)
            }
        }
        row.append(field)
        if i >= n {
            return .recordComplete
        }
        let b = bytes[i]
        if b == delimiter {
            return .fieldComplete
        }
        if b == 0x0A {
            consumeLF()
            return .recordComplete
        }
        if b == 0x0D, i + 1 < n, bytes[i + 1] == 0x0A {
            consumeCRLF()
            return .recordComplete
        }
        throw error(.textAfterClosingQuote, at: i)
    }

    private mutating func consumeLF() {
        i += 1
        line += 1
        lineStartByte = i
    }

    private mutating func consumeCRLF() {
        i += 2
        line += 1
        lineStartByte = i
    }
}
