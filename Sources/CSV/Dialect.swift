import Foundation

/// How the input is delimited and quoted, and how strictly it is parsed.
///
/// A dialect is a value: the defaults describe plain RFC 4180 CSV (comma
/// delimiter, double-quote, CRLF record ends, BOM rejected, no trimming,
/// strict mode). Every option is independent.
public struct Dialect: Equatable, Sendable {
    /// The field delimiter. Defaults to `,`.
    public var delimiter: Unicode.Scalar
    /// The quote character. Defaults to `"`.
    public var quote: Unicode.Scalar
    /// The record end written by the writer. Defaults to CRLF.
    public var recordEnd: RecordEnd
    /// What to do with a byte order mark at the start of the input.
    public var bom: BOMHandling
    /// Whether to trim ASCII whitespace around unquoted fields.
    public var trim: Bool
    /// Whether to accept common malformations as warnings instead of errors.
    public var lenient: Bool
    /// The longest row, in Unicode scalars, that the streaming reader
    /// (`CSVStreamParser`) will buffer before it stops with a
    /// `limitExceeded` error. Defaults to 4,194,304 (4 Mi scalars); `nil`
    /// removes the limit. The streaming reader keeps about 12 bytes of
    /// state per scalar of the current row, so this bounds its memory for
    /// untrusted input. The batch reader (`CSV.parse`) already holds the
    /// whole input and ignores this option.
    public var maxRowLength: Int?

    /// The record end the writer emits between rows.
    public enum RecordEnd: Equatable, Sendable {
        case crlf
        case lf
        case cr
    }

    /// How a byte order mark at the start of the input is handled.
    public enum BOMHandling: Equatable, Sendable {
        /// A BOM is an error (strict).
        case reject
        /// A BOM is stripped silently.
        case strip
        /// A BOM is stripped and reported as a warning (lenient).
        case stripWithWarning
    }

    public init(
        delimiter: Unicode.Scalar = ",".unicodeScalars.first!,
        quote: Unicode.Scalar = "\"".unicodeScalars.first!,
        recordEnd: RecordEnd = .crlf,
        bom: BOMHandling = .reject,
        trim: Bool = false,
        lenient: Bool = false,
        maxRowLength: Int? = 4_194_304
    ) {
        self.delimiter = delimiter
        self.quote = quote
        self.recordEnd = recordEnd
        self.bom = bom
        self.trim = trim
        self.lenient = lenient
        self.maxRowLength = maxRowLength
    }
}

extension Dialect {
    /// Validates the dialect. The delimiter and quote must each be a single
    /// scalar that is not a line break (LF or CR), not U+FEFF, and not the
    /// other.
    /// Returns an error message, or `nil` when the dialect is valid.
    func validate() -> String? {
        if isLineBreak(delimiter) {
            return "delimiter must not be a line break"
        }
        if isLineBreak(quote) {
            return "quote must not be a line break"
        }
        if delimiter == quote {
            return "delimiter and quote must differ"
        }
        if delimiter == "\u{FEFF}" || quote == "\u{FEFF}" {
            // Output starting with it would be read as a byte order mark.
            return "delimiter and quote must not be U+FEFF"
        }
        if let m = maxRowLength, m < 1 {
            return "maxRowLength must be at least 1"
        }
        return nil
    }

    private func isLineBreak(_ s: Unicode.Scalar) -> Bool {
        s == "\n" || s == "\r"
    }
}
