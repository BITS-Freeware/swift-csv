import Foundation

/// A resumable, chunk-driven CSV reader. The batch reader (`CSV.parse`) runs
/// on it too, so both give the same rows, errors, and warnings.
///
/// Feed it `Data` chunks of any size, even one byte at a time. A quoted
/// field, a CRLF record end, a doubled quote, or a multi-byte character may
/// all be split across chunks; the parser waits for the next chunk where it
/// can't yet tell what it is looking at.
///
/// Memory is bounded by the longest row, not the whole input: the parser
/// holds the bytes of the current row and its fields, plus at most one 64 KB
/// slice of the chunk being fed. `Dialect.maxRowLength` caps that row, so
/// untrusted input cannot exhaust memory with one huge or unclosed quoted
/// field; the parser then stops with a `limitExceeded` error, at the same
/// place whatever the chunk sizes.
///
/// The parser is a non-Sendable reference type: use one instance from one
/// task at a time. `onRow` is called synchronously from `feed` and `finish`.
///
/// Positions in errors and warnings: 1-based line, 1-based column in Unicode
/// scalars, 0-based byte offset.
public final class CSVStreamParser {
    /// Called once per completed row, in order, including the header row.
    public let onRow: ([String]) -> Void

    /// The error that stopped the parse, if any. Once set, further `feed`
    /// calls are ignored and `finish` does nothing.
    public internal(set) var error: CSVError?

    /// The warnings recorded by the lenient reader.
    public internal(set) var warnings: [CSVWarning] = []

    // MARK: - Dialect

    let dialect: Dialect
    /// The UTF-8 bytes of the delimiter and of the quote.
    let delimiter: [UInt8]
    let quote: [UInt8]
    /// `Dialect.maxRowLength`, or `nil` for the batch reader.
    let rowLimit: Int?

    // MARK: - Input buffer. Every `Int` position below is an index into it.

    /// The bytes that are still needed: the current row, at least.
    var buffer: [UInt8] = []
    /// The offset in the input of `buffer[0]`.
    var bufferOffset = 0
    /// The end of the bytes that were checked to be whole, well-formed UTF-8
    /// sequences. The parser reads no further.
    var checkedEnd = 0
    /// The largest `buffer` has grown to (for tests of the memory bound).
    var peakBufferedBytes = 0
    /// `feed` parses its chunk this many bytes at a time, so a large chunk
    /// does not become a large buffer.
    static let sliceSize = 65_536

    // MARK: - Position

    var position = 0
    var line = 1
    var lineStart = 0
    var rowStart = 0
    var rowLine = 1
    private var started = false
    var finished = false

    // MARK: - Row state

    enum Phase {
        /// At the start of a field: decide quoted or unquoted.
        case fieldStart
        /// Inside an unquoted field's content.
        case unquoted
        /// Inside a quoted field's content (opening quote consumed).
        case quoted
        /// Just after a quoted field's closing quote.
        case afterClosingQuote
        /// Lenient mode: text after a closing quote, kept as content.
        case textAfterQuote
    }
    var phase: Phase = .fieldStart
    /// The content of the current field that was copied out of `buffer`.
    var field: [UInt8] = []
    var row: [String] = []
    /// The first line of each row, when the batch reader asks for them.
    private var rowLines: [Int]?
    /// The field count of the first row.
    var expectedFields: Int?

    // MARK: - Counting scalars without going over a line or a row twice

    /// The scalars of the current line before `columnMark`.
    var columnMark = 0
    var columnCount = 0
    /// The scalars of the current row before `rowMark`.
    var rowMark = 0
    var rowCount = 0

    // MARK: - Init

    /// - Parameters:
    ///   - dialect: the dialect to parse with. An invalid dialect is
    ///     reported as `error` up front, exactly like `CSV.parse`.
    ///   - onRow: called once per completed row, in order.
    public convenience init(dialect: Dialect = Dialect(), onRow: @escaping ([String]) -> Void) {
        self.init(dialect: dialect, rowLimit: dialect.maxRowLength, onRow: onRow)
    }

    init(dialect: Dialect, rowLimit: Int?, onRow: @escaping ([String]) -> Void) {
        self.dialect = dialect
        self.delimiter = Array(String(dialect.delimiter).utf8)
        self.quote = Array(String(dialect.quote).utf8)
        self.rowLimit = rowLimit
        self.onRow = onRow
        if let message = dialect.validate() {
            self.error = CSVError(kind: .invalidDialect, message: message)
        }
    }

    // MARK: - Feeding

    /// Feed the next chunk of the input. Chunks may be any size, down to a
    /// single byte. Once `error` is set, further calls are ignored.
    public func feed(_ data: Data) {
        var start = data.startIndex
        while start < data.endIndex, error == nil, !finished {
            let end = data.index(start, offsetBy: Self.sliceSize, limitedBy: data.endIndex) ?? data.endIndex
            buffer.append(contentsOf: data[start..<end])
            peakBufferedBytes = max(peakBufferedBytes, buffer.count)
            parseBuffer()
            compact()
            start = end
        }
    }

    /// Parses the whole input at once, without copying it a slice at a time.
    /// Returns the line that each row starts on.
    func parseAll(_ bytes: [UInt8]) -> [Int] {
        guard error == nil else { return [] }
        rowLines = []
        buffer = bytes
        parseBuffer()
        finish()
        return rowLines ?? []
    }

    /// Signal the end of the input. Flushes any pending field and reports
    /// an unclosed quote (strict) or warning (lenient) if the input ended
    /// inside a quoted field.
    public func finish() {
        guard error == nil, !finished else { return }
        finished = true
        if checkedEnd < buffer.count {
            // The input ended inside a multi-byte sequence.
            failUTF8()
            return
        }
        scan()
        if error == nil { flushEndOfInput() }
        buffer = []
    }

    /// Parses as far as the buffered bytes allow.
    private func parseBuffer() {
        let bytes = buffer
        var end = checkedEnd
        var isValid = true
        checking: while end < bytes.count {
            if bytes[end] < 0x80 { end += 1; continue }
            switch checkUTF8(bytes, at: end) {
            case .valid(let length): end += length
            case .incomplete: break checking
            case .invalid: isValid = false; break checking
            }
        }
        checkedEnd = end
        if !started, checkedEnd > 0 {
            started = true
            readByteOrderMark()
        }
        scan()
        // An error in the text before the bad bytes comes first.
        if error == nil, !isValid { failUTF8() }
    }

    private func readByteOrderMark() {
        guard buffer.starts(with: [0xEF, 0xBB, 0xBF]) else { return }
        switch dialect.bom {
        case .reject:
            error = error(.byteOrderMark, at: 0)
        case .strip:
            position = 3
        case .stripWithWarning:
            warnings.append(warning(.byteOrderMark, at: 0))
            position = 3
        }
    }

    /// Emits the row that ends at the end of the input without a record end.
    private func flushEndOfInput() {
        switch phase {
        case .fieldStart:
            // After a record end (or in an empty input) there is no row.
            // After a delimiter there is one more field, which is empty.
            guard !row.isEmpty else { return }
            row.append("")
        case .unquoted:
            row.append(takeField(trim: dialect.trim))
        case .afterClosingQuote, .textAfterQuote:
            row.append(takeField(trim: false))
        case .quoted:
            // The quote was never closed.
            guard dialect.lenient else {
                error = error(.unclosedQuote, at: checkedEnd)
                return
            }
            warnings.append(warning(.unclosedQuote, at: checkedEnd))
            row.append(takeField(trim: false))
        }
        emitRow()
    }

    /// Drops the bytes that nothing refers to any more: the ones before the
    /// current row and the current line.
    private func compact() {
        let unused = min(position, lineStart, rowStart)
        guard unused > 0 else { return }
        buffer.removeSubrange(..<unused)
        bufferOffset += unused
        checkedEnd -= unused
        position -= unused
        lineStart -= unused
        rowStart -= unused
        columnMark -= unused
        rowMark -= unused
    }

    // MARK: - Rows and fields

    /// The current field's text; the field is then empty again.
    func takeField(trim: Bool) -> String {
        defer { field.removeAll(keepingCapacity: field.count < 4096) }
        return text(field[...], trim: trim)
    }

    func text(_ bytes: ArraySlice<UInt8>, trim: Bool) -> String {
        var bytes = bytes
        if trim {
            while let first = bytes.first, first == 0x20 || first == 0x09 { bytes.removeFirst() }
            while let last = bytes.last, last == 0x20 || last == 0x09 { bytes.removeLast() }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Hands over the finished row. The caller has moved past its record end.
    func emitRow() {
        if let expectedFields, row.count != expectedFields {
            // A row starts at the start of a line.
            let offset = bufferOffset + rowStart
            guard dialect.lenient else {
                error = CSVError(kind: .raggedRow, line: rowLine, column: 1, byteOffset: offset)
                row = []
                return
            }
            warnings.append(CSVWarning(kind: .raggedRow, line: rowLine, column: 1, byteOffset: offset))
        }
        if expectedFields == nil { expectedFields = row.count }
        rowLines?.append(rowLine)
        onRow(row)
        row = []
        row.reserveCapacity(min(expectedFields ?? 0, 1024))
        rowStart = position
        rowLine = line
        rowMark = position
        rowCount = 0
    }

    // MARK: - Positions

    func error(_ kind: CSVError.Kind, at index: Int) -> CSVError {
        CSVError(kind: kind, line: line, column: column(at: index), byteOffset: bufferOffset + index)
    }

    func warning(_ kind: CSVWarning.Kind, at index: Int) -> CSVWarning {
        CSVWarning(kind: kind, line: line, column: column(at: index), byteOffset: bufferOffset + index)
    }

    /// The 1-based column of `index`, which is on the current line and not
    /// before any index asked for earlier on this line.
    private func column(at index: Int) -> Int {
        if columnMark < lineStart {
            columnMark = lineStart
            columnCount = 0
        }
        columnCount += scalarCount(buffer, columnMark..<index)
        columnMark = index
        return columnCount + 1
    }

    /// Whether the current row's scalars before `index` outnumber the limit;
    /// if so, stops the parse. Checked before any other problem at `index` is
    /// reported and before the row is handed over, so the result does not
    /// depend on how the input is split into chunks.
    func failsRowLimit(at index: Int) -> Bool {
        // A row has no more scalars than bytes.
        guard let rowLimit, index - rowStart > rowLimit else { return false }
        rowCount += scalarCount(buffer, rowMark..<index)
        rowMark = index
        guard rowCount > rowLimit else { return false }
        error = CSVError(
            kind: .limitExceeded,
            line: rowLine,
            column: 1,
            byteOffset: bufferOffset + rowStart,
            message: "row is longer than maxRowLength (\(rowLimit) scalars)"
        )
        return true
    }

    /// Stops the parse with `invalidUTF8` at the first unchecked byte.
    private func failUTF8() {
        // A CR may still be waiting for the byte after it.
        if position < checkedEnd, buffer[position] == 0x0D {
            line += 1
            lineStart = position + 1
        }
        error = error(.invalidUTF8, at: checkedEnd)
    }
}
