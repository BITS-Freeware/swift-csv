import Foundation

/// A problem the lenient reader accepted instead of rejecting.
///
/// Each warning carries the position in the input where the problem was
/// found: the 1-based line, the 1-based column (Unicode scalars), and the
/// 0-based byte offset.
public struct CSVWarning: Equatable, Sendable, CustomStringConvertible {
    public enum Kind: Equatable, Sendable {
        /// A quote character inside an unquoted field (kept as content).
        case quoteInUnquotedField
        /// A quoted field that is never closed (kept as content to EOF).
        case unclosedQuote
        /// Text after the closing quote of a quoted field (kept as content).
        case textAfterClosingQuote
        /// A CR that is not part of a CRLF record end (treated as a record end).
        case bareCarriageReturn
        /// A byte order mark at the start of the input (stripped).
        case byteOrderMark
        /// A row has a different field count than the first row.
        case raggedRow
        /// A header name is empty (lenient mode).
        case emptyHeaderName
        /// A header name appears more than once (lenient mode).
        case duplicateHeaderName
    }

    public let kind: Kind
    public let line: Int?
    public let column: Int?
    public let byteOffset: Int?

    public var description: String {
        switch (kind, line, column, byteOffset) {
        case let (kind, line?, column?, offset?):
            return "\(kind) at line \(line), column \(column), byte offset \(offset)"
        case let (kind, line?, column?, _):
            return "\(kind) at line \(line), column \(column)"
        default:
            return "\(kind)"
        }
    }

    init(kind: Kind, line: Int? = nil, column: Int? = nil, byteOffset: Int? = nil) {
        self.kind = kind
        self.line = line
        self.column = column
        self.byteOffset = byteOffset
    }
}
