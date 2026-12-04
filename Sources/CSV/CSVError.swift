import Foundation

/// Errors produced by the CSV library.
///
/// Every error carries the position in the input where the problem was
/// found: the 1-based line, the 1-based column (Unicode scalars), and the
/// 0-based byte offset. `notImplemented` has no position.
public struct CSVError: Error, CustomStringConvertible, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A quote character inside an unquoted field.
        case quoteInUnquotedField
        /// A quoted field that is never closed.
        case unclosedQuote
        /// Text after the closing quote of a quoted field.
        case textAfterClosingQuote
        /// A CR that is not part of a CRLF record end (strict mode).
        case bareCarriageReturn
        /// A byte order mark at the start of the input (strict mode).
        case byteOrderMark
        /// The input is not valid UTF-8.
        case invalidUTF8
        /// A row has a different field count than the header (strict mode).
        case raggedRow
        /// A header name is empty (strict mode).
        case emptyHeaderName
        /// A header name appears more than once (strict mode).
        case duplicateHeaderName
        /// The dialect is invalid (e.g. a line-break delimiter).
        case invalidDialect
        /// A field's text does not parse as the expected scalar type
        /// (e.g. `notanint` for an `Int` column).
        case invalidField
        /// A required column is absent from the header.
        case missingColumn
        /// The row type is not flat: a nested struct, array, or other
        /// non-scalar type was encountered.
        case notFlat
        /// A row is longer than `Dialect.maxRowLength` (streaming reader).
        case limitExceeded
        /// A feature of the library is not implemented yet.
        case notImplemented
    }

    public let kind: Kind
    public let line: Int?
    public let column: Int?
    public let byteOffset: Int?
    public let message: String?

    public var description: String {
        switch (kind, line, column, byteOffset) {
        case (.notImplemented, _, _, _):
            return "not implemented"
        case let (kind, line?, column?, offset?):
            return "\(kind) at line \(line), column \(column), byte offset \(offset)"
        case let (kind, line?, column?, _):
            return "\(kind) at line \(line), column \(column)"
        default:
            if let message { return "\(kind): \(message)" }
            return "\(kind)"
        }
    }

    init(kind: Kind, line: Int? = nil, column: Int? = nil, byteOffset: Int? = nil, message: String? = nil) {
        self.kind = kind
        self.line = line
        self.column = column
        self.byteOffset = byteOffset
        self.message = message
    }
}
