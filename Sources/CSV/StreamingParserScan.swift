import Foundation

/// The state machine of `CSVStreamParser`, over the bytes of the input.
///
/// Ordinary content is skipped a run at a time and copied once. Where a
/// decision needs the byte after the current one (CRLF or a bare CR, a
/// doubled quote or a closing one) and that byte hasn't arrived yet, the scan
/// stops there and starts again from the same place with the next chunk.
extension CSVStreamParser {
    private static let lf: UInt8 = 0x0A
    private static let cr: UInt8 = 0x0D

    func scan() {
        guard error == nil else { return }
        // A second reference to the storage: nothing below changes `buffer`.
        let bytes = buffer
        while error == nil, position < checkedEnd {
            let isWaiting: Bool
            switch phase {
            case .fieldStart:
                isWaiting = false
                if Self.has(quote, in: bytes, at: position, end: checkedEnd) {
                    position += quote.count
                    phase = .quoted
                } else {
                    phase = .unquoted
                }
            case .unquoted: isWaiting = scanText(bytes, quoteIsStray: true)
            case .textAfterQuote: isWaiting = scanText(bytes, quoteIsStray: false)
            case .quoted: isWaiting = scanQuoted(bytes)
            case .afterClosingQuote: isWaiting = scanAfterQuote(bytes)
            }
            if isWaiting { break }
        }
        if error == nil { _ = failsRowLimit(at: position) }
    }

    /// Whether `token` (the delimiter or the quote) is at `index`.
    @inline(__always)
    private static func has(_ token: [UInt8], in bytes: [UInt8], at index: Int, end: Int) -> Bool {
        guard index < end, bytes[index] == token[0] else { return false }
        if token.count == 1 { return true }
        guard index + token.count <= end else { return false }
        for k in 1..<token.count where bytes[index + k] != token[k] { return false }
        return true
    }

    /// Scans an unquoted field, or the text after a closing quote, up to its
    /// end. Returns true to wait for more input.
    private func scanText(_ bytes: [UInt8], quoteIsStray: Bool) -> Bool {
        let end = checkedEnd
        let delimiterLead = delimiter[0]
        let quoteLead = quoteIsStray ? quote[0] : delimiterLead
        let start = position
        var i = start
        while i < end {
            let byte = bytes[i]
            if byte != delimiterLead, byte != quoteLead, byte != Self.lf, byte != Self.cr {
                i += 1
                continue
            }
            if byte == Self.lf || byte == Self.cr {
                let length = recordEndLength(bytes, at: i)
                if length == 0 { break }
                finishText(bytes, start..<i, trim: quoteIsStray && dialect.trim)
                endRow(at: i, length: length)
                return false
            }
            if Self.has(delimiter, in: bytes, at: i, end: end) {
                finishText(bytes, start..<i, trim: quoteIsStray && dialect.trim)
                position = i + delimiter.count
                phase = .fieldStart
                return false
            }
            if quoteIsStray, Self.has(quote, in: bytes, at: i, end: end) {
                if failsRowLimit(at: i) { return true }
                guard dialect.lenient else {
                    error = error(.quoteInUnquotedField, at: i)
                    return true
                }
                warnings.append(warning(.quoteInUnquotedField, at: i))
                i += quote.count
                continue
            }
            i += 1
        }
        field.append(contentsOf: bytes[start..<i])
        position = i
        return true
    }

    private func finishText(_ bytes: [UInt8], _ range: Range<Int>, trim: Bool) {
        if field.isEmpty {
            row.append(text(bytes[range], trim: trim))
        } else {
            field.append(contentsOf: bytes[range])
            row.append(takeField(trim: trim))
        }
    }

    /// Scans a quoted field up to its closing quote.
    private func scanQuoted(_ bytes: [UInt8]) -> Bool {
        let end = checkedEnd
        let quoteLead = quote[0]
        var start = position
        var i = start
        var isWaiting = true
        while i < end {
            let byte = bytes[i]
            if byte != quoteLead, byte != Self.lf, byte != Self.cr {
                i += 1
            } else if byte == Self.lf {
                i += 1
                startLine(at: i)
            } else if byte == Self.cr {
                // CRLF is one line break, which the LF counts.
                if i + 1 == end, !finished { break }
                i += 1
                if i == end || bytes[i] != Self.lf { startLine(at: i) }
            } else if Self.has(quote, in: bytes, at: i, end: end) {
                let next = i + quote.count
                if next == end, !finished { break }
                if Self.has(quote, in: bytes, at: next, end: end) {
                    // A doubled quote stands for one.
                    field.append(contentsOf: bytes[start..<next])
                    i = next + quote.count
                    start = i
                } else {
                    field.append(contentsOf: bytes[start..<i])
                    i = next
                    start = i
                    phase = .afterClosingQuote
                    isWaiting = false
                    break
                }
            } else {
                i += 1
            }
        }
        field.append(contentsOf: bytes[start..<i])
        position = i
        return isWaiting
    }

    private func scanAfterQuote(_ bytes: [UInt8]) -> Bool {
        let i = position
        if Self.has(delimiter, in: bytes, at: i, end: checkedEnd) {
            row.append(takeField(trim: false))
            position = i + delimiter.count
            phase = .fieldStart
        } else if bytes[i] == Self.lf || bytes[i] == Self.cr {
            let length = recordEndLength(bytes, at: i)
            if length == 0 { return true }
            row.append(takeField(trim: false))
            endRow(at: i, length: length)
        } else if failsRowLimit(at: i) {
            return true
        } else if dialect.lenient {
            warnings.append(warning(.textAfterClosingQuote, at: i))
            phase = .textAfterQuote
        } else {
            error = error(.textAfterClosingQuote, at: i)
        }
        return false
    }

    /// The length of the record end at `i`, an LF or a CR. Zero when there is
    /// none to act on yet: the byte after a CR hasn't arrived, or the CR is an
    /// error.
    private func recordEndLength(_ bytes: [UInt8], at i: Int) -> Int {
        if failsRowLimit(at: i) { return 0 }
        if bytes[i] == Self.lf { return 1 }
        if i + 1 == checkedEnd, !finished { return 0 }
        if i + 1 < checkedEnd, bytes[i + 1] == Self.lf { return 2 }
        if dialect.recordEnd == .cr { return 1 }
        guard dialect.lenient else {
            error = error(.bareCarriageReturn, at: i)
            return 0
        }
        warnings.append(warning(.bareCarriageReturn, at: i))
        return 1
    }

    private func endRow(at i: Int, length: Int) {
        position = i + length
        startLine(at: position)
        phase = .fieldStart
        emitRow()
    }

    private func startLine(at index: Int) {
        line += 1
        lineStart = index
    }
}
