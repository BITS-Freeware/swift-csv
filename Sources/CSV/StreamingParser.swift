import Foundation

/// A resumable, chunk-driven CSV reader.
///
/// Feed it `Data` chunks in any size (even one byte at a time) and it
/// produces the exact same rows, errors and warnings as the batch reader
/// (`CSV.parse`) would for the same input. A quoted field, a CRLF record
/// end, a doubled quote, or a multi-byte character may all be split across
/// chunk boundaries; the parser holds back the last decoded scalar as
/// lookahead so it never commits a decision it can't yet verify.
///
/// Memory is bounded by the longest row, not the whole input: the parser
/// holds the scalars of the current row (about 12 bytes of state per scalar)
/// plus one lookahead scalar. `Dialect.maxRowLength` caps that row, so
/// untrusted input cannot exhaust memory with one huge or unclosed quoted
/// field; the parser then stops with a `limitExceeded` error.
///
/// The parser is a non-Sendable reference type: use one instance from one
/// task at a time. `onRow` is called synchronously from `feed` and `finish`.
///
/// Positions in errors and warnings match the batch reader: 1-based line,
/// 1-based column in Unicode scalars, 0-based byte offset.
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
    let delimiter: Unicode.Scalar
    let quote: Unicode.Scalar
    let lenient: Bool

    // MARK: - Decoded scalar buffer

    /// Decoded scalars of everything fed so far (the BOM, if stripped, is
    /// skipped by advancing `i`, not by removing it). `byteOffset[i]` is the
    /// 0-based byte offset of `scalars[i]` in the input.
    var scalars: [Unicode.Scalar] = []
    var byteOffset: [Int] = []
    /// Bytes of the current chunk that have not yet been decoded (an
    /// incomplete multi-byte sequence at the end of the previous chunk).
    private var pendingBytes: [UInt8] = []
    /// 0-based byte offset of `pendingBytes[0]` in the input.
    private var pendingStartByte = 0

    // MARK: - Parser state (mirrors CSVParser)

    var i = 0
    var line = 1
    var lineStart = 0
    var rowStart = 0
    var rowLine = 1
    var rowLineStart = 0
    var headerCount: Int? = nil
    var row: [String] = []
    private var bomChecked = false
    private var finished = false
    /// True once the parser has seen at least one non-BOM scalar. The batch
    /// parser returns no rows for empty (or BOM-only) input, so the EOF
    /// flush must not emit a row unless real content was present.
    private var sawContent = false
    /// True when the most recently completed action was a record end (the
    /// row was already emitted and no new field started). The batch parser
    /// returns at EOF in that case without emitting another row; it only
    /// emits a row at EOF when the input ends on a delimiter (a new empty
    /// field is in progress).
    private var endedOnRecordEnd = false

    // MARK: - Field state (the resumable part)

    enum Phase {
        /// At the start of a field: decide quoted vs unquoted.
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
    /// The content of the field currently being built.
    var field = ""

    // MARK: - Init

    /// - Parameters:
    ///   - dialect: the dialect to parse with. An invalid dialect is
    ///     reported as `error` up front, exactly like `CSV.parse`.
    ///   - onRow: called once per completed row, in order.
    public init(dialect: Dialect, onRow: @escaping ([String]) -> Void) {
        self.dialect = dialect
        self.delimiter = dialect.delimiter
        self.quote = dialect.quote
        self.lenient = dialect.lenient
        self.onRow = onRow
        if let message = dialect.validate() {
            self.error = CSVError(kind: .invalidDialect, message: message)
        }
    }

    // MARK: - Feeding

    /// Feed the next chunk of the input. Chunks may be any size, down to a
    /// single byte. Once `error` is set, further calls are ignored.
    public func feed(_ data: Data) {
        guard error == nil, !finished else { return }
        decode(data)
        step()
        enforceRowLimit()
        compact()
    }

    /// Signal the end of the input. Flushes any pending field and reports
    /// an unclosed quote (strict) or warning (lenient) if the input ended
    /// inside a quoted field.
    public func finish() {
        guard error == nil, !finished else { return }
        finished = true
        step()
        enforceRowLimit()
        if error == nil, sawContent { flushEOF() }
    }

    /// Emits the row that ends at EOF, mirroring the batch parser's
    /// `.recordComplete` handling when a field reaches the end of the input
    /// without a trailing record end (e.g. `parse("a,b")` -> `[[a, b]]`).
    /// If the input ended on a record end the last row was already emitted
    /// and no new field started, so nothing is emitted.
    private func flushEOF() {
        if endedOnRecordEnd { return }
        switch phase {
        case .fieldStart:
            // The input ended exactly on a field boundary, after a
            // delimiter: the final field is empty.
            row.append("")
            emitRow()
        case .unquoted:
            row.append(trimmed(field))
            emitRow()
        case .afterClosingQuote:
            row.append(field)
            emitRow()
        case .textAfterQuote:
            row.append(field)
            emitRow()
        case .quoted:
            // Reached EOF inside a quoted field: the quote was never closed.
            let p = eofPosition
            if lenient {
                warnings.append(CSVWarning(kind: .unclosedQuote, line: p.line, column: p.column, byteOffset: p.byteOffset))
                row.append(field)
                emitRow()
            } else {
                error = CSVError(kind: .unclosedQuote, line: p.line, column: p.column, byteOffset: p.byteOffset)
            }
        }
    }

    // MARK: - UTF-8 decoding

    /// Decodes `data` (appended to any pending bytes) into the scalar
    /// buffer, keeping an incomplete trailing multi-byte sequence pending.
    private func decode(_ data: Data) {
        var bytes = pendingBytes
        let base = pendingStartByte
        bytes.append(contentsOf: data)
        pendingBytes = []
        pendingStartByte = 0

        var idx = 0
        let count = bytes.count
        while idx < count {
            let lead = bytes[idx]
            if lead < 0x80 {
                // ASCII fast path: the byte is its own scalar and is always
                // valid UTF-8, so skip the multi-byte length/decode machinery.
                scalars.append(Unicode.Scalar(lead))
                byteOffset.append(base + idx)
                idx += 1
                continue
            }
            let len = utf8Length(lead)
            if idx + len > count {
                // Incomplete sequence at the end: hold it back.
                pendingBytes = Array(bytes[idx...])
                pendingStartByte = base + idx
                break
            }
            var value = UInt32(lead)
            switch len {
            case 1:
                // A stray continuation byte (0x80-0xBF) or an overlong lead
                // that utf8Length maps to length 1: decode it as itself, so
                // the Unicode.Scalar check below rejects it as invalid UTF-8.
                break
            case 2:
                value = UInt32(lead & 0x1F) << 6
                value |= UInt32(bytes[idx + 1] & 0x3F)
            case 3:
                value = UInt32(lead & 0x0F) << 12
                value |= UInt32(bytes[idx + 1] & 0x3F) << 6
                value |= UInt32(bytes[idx + 2] & 0x3F)
            default:
                value = UInt32(lead & 0x07) << 18
                value |= UInt32(bytes[idx + 1] & 0x3F) << 12
                value |= UInt32(bytes[idx + 2] & 0x3F) << 6
                value |= UInt32(bytes[idx + 3] & 0x3F)
            }
            if let s = Unicode.Scalar(value) {
                scalars.append(s)
                byteOffset.append(base + idx)
            } else {
                // Invalid UTF-8: report it and stop.
                error = CSVError(kind: .invalidUTF8, line: line, column: column(at: scalars.count), byteOffset: base + idx)
                return
            }
            idx += len
        }
    }

    private func utf8Length(_ lead: UInt8) -> Int {
        if lead < 0x80 { return 1 }
        if lead & 0xE0 == 0xC0 { return 2 }
        if lead & 0xF0 == 0xE0 { return 3 }
        if lead & 0xF8 == 0xF0 { return 4 }
        return 1
    }

    /// Keeps memory flat on large input: once the parse has advanced past a
    /// scalar it will never read again, that scalar is dropped from the
    /// buffer. The state machine only ever reads `scalars[i]` and, for CRLF /
    /// doubled-quote lookahead, `scalars[i + 1]`; a field's content is copied
    /// into `field` as it is read, so everything strictly before the oldest
    /// live index is dead. The live indices are `i` (the cursor) and the
    /// position anchors `lineStart`, `rowStart`, `rowLineStart`, which are
    /// still needed for error/warning positions. We therefore keep only the
    /// tail from `min(i, lineStart, rowStart, rowLineStart)` onward and shift
    /// every index by exactly that amount, so no live index is ever
    /// invalidated.
    ///
    /// The tail is rebuilt as a fresh array (rather than `removeFirst`) so the
    /// old, large buffer is deallocated: `removeFirst` shrinks `count` but
    /// keeps the buffer's capacity, which would pin memory at the input's
    /// high-water size. The live tail is small (the current row plus one
    /// lookahead scalar), so the copy is O(1) per feed.
    private func compact() {
        let keepFrom = min(i, lineStart, rowStart, rowLineStart)
        guard keepFrom > 0 else { return }
        scalars = Array(scalars[keepFrom...])
        byteOffset = Array(byteOffset[keepFrom...])
        i -= keepFrom
        lineStart -= keepFrom
        rowStart -= keepFrom
        rowLineStart -= keepFrom
    }

    // MARK: - Positions (mirror CSVParser)

    func column(at idx: Int) -> Int {
        return idx - lineStart + 1
    }

    private func byteAt(_ idx: Int) -> Int {
        return idx < byteOffset.count ? byteOffset[idx] : (byteOffset.last ?? 0)
    }

    func error(_ kind: CSVError.Kind, at idx: Int) -> CSVError {
        CSVError(kind: kind, line: line, column: column(at: idx), byteOffset: byteAt(idx))
    }

    func warning(_ kind: CSVWarning.Kind, at idx: Int) -> CSVWarning {
        CSVWarning(kind: kind, line: line, column: column(at: idx), byteOffset: byteAt(idx))
    }

    private func position(at idx: Int, line: Int, lineStart: Int) -> (line: Int, column: Int, byteOffset: Int) {
        (line, idx - lineStart + 1, byteAt(idx))
    }

    private var eofPosition: (line: Int, column: Int, byteOffset: Int) {
        (line, scalars.count - lineStart + 1, byteOffset.last.map { $0 + 1 } ?? 0)
    }

    // MARK: - The resumable state machine

    /// Runs the parse as far as the buffered scalars allow. The batch
    /// parser's inner loops only ever inspect `scalars[i+1]`, so a scalar
    /// can be committed once the next one is buffered or the input is
    /// finished.
    private func step() {
        // BOM handling, on the very first scalar of the input.
        if !bomChecked, i < scalars.count {
            bomChecked = true
            if scalars[i] == "\u{FEFF}" {
                switch dialect.bom {
                case .reject:
                    error = error(.byteOrderMark, at: 0)
                    return
                case .strip:
                    i = 1
                case .stripWithWarning:
                    warnings.append(warning(.byteOrderMark, at: 0))
                    i = 1
                }
            }
        }
        while i < scalars.count {
            // Hold back the last buffered scalar as lookahead.
            if i + 1 < scalars.count || finished {
                processScalar()
                if error != nil { return }
            } else {
                break
            }
        }
    }

    private func processScalar() {
        sawContent = true
        endedOnRecordEnd = false
        switch phase {
        case .fieldStart:
            stepFieldStart()
        case .unquoted:
            stepUnquoted()
        case .quoted:
            stepQuoted()
        case .afterClosingQuote:
            stepAfterClosingQuote()
        case .textAfterQuote:
            stepTextAfterQuote()
        }
    }

    // MARK: - Row emission (mirrors the main loop's .recordComplete)

    func emitRow() {
        if let hc = headerCount, row.count != hc {
            let p = position(at: rowStart, line: rowLine, lineStart: rowLineStart)
            if lenient {
                warnings.append(CSVWarning(kind: .raggedRow, line: p.line, column: p.column, byteOffset: p.byteOffset))
            } else {
                error = CSVError(kind: .raggedRow, line: p.line, column: p.column, byteOffset: p.byteOffset)
                row = []
                return
            }
        }
        if headerCount == nil { headerCount = row.count }
        onRow(row)
        row = []
        rowStart = i
        rowLine = line
        rowLineStart = lineStart
        endedOnRecordEnd = true
    }

    // MARK: - Consume record ends (mirror CSVParser)

    func consumeLF() {
        i += 1
        line += 1
        lineStart = i
    }

    func consumeCRLF() {
        i += 2
        line += 1
        lineStart = i
    }

    func consumeCR() {
        i += 1
        line += 1
        lineStart = i
    }

    // MARK: - Trimming (mirror CSVParser)

    func trimmed(_ f: String) -> String {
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
}
