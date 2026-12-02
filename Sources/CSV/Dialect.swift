import Foundation

/// How the input is delimited and quoted, and how strictly it is parsed.
///
/// A dialect is a value: the defaults describe plain RFC 4180 CSV (comma
/// delimiter, double-quote, CRLF record ends, BOM rejected, no trimming,
/// strict mode). Every option is independent.
public struct Dialect: Equatable {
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

    /// The record end the writer emits between rows.
    public enum RecordEnd: Equatable {
        case crlf
        case lf
        case cr
    }

    /// How a byte order mark at the start of the input is handled.
    public enum BOMHandling: Equatable {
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
        lenient: Bool = false
    ) {
        self.delimiter = delimiter
        self.quote = quote
        self.recordEnd = recordEnd
        self.bom = bom
        self.trim = trim
        self.lenient = lenient
    }
}

extension Dialect {
    /// Validates the dialect. The delimiter and quote must each be a single
    /// scalar that is not a line break (LF or CR) and not the other.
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
        return nil
    }

    private func isLineBreak(_ s: Unicode.Scalar) -> Bool {
        s == "\n" || s == "\r"
    }
}
