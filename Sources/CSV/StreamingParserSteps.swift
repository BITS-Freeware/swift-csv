import Foundation

/// The per-scalar state machine of `CSVStreamParser`. Each `step*` method
/// processes exactly one buffered scalar (`scalars[i]`) and advances `i`
/// past everything it has fully consumed, mirroring the batch parser's
/// `parseField` / `parseUnquotedField` / `parseQuotedField` / `finishField`.
///
/// A method may need to look one scalar ahead (`scalars[i + 1]`) to decide
/// between CRLF and a bare CR, or between a doubled quote and a closing
/// quote. The main loop (`step`) only calls a `step*` method when that
/// lookahead scalar is already buffered or the input is finished, so a
/// decision is never committed on a scalar that might turn out to be the
/// first half of a split sequence.
extension CSVStreamParser {
    // MARK: - Field start (mirrors parseField)

    func stepFieldStart() {
        if scalars[i] == quote {
            field = ""
            i += 1 // opening quote
            phase = .quoted
        } else {
            field = ""
            phase = .unquoted
        }
    }

    // MARK: - Unquoted field (mirrors parseUnquotedField)

    func stepUnquoted() {
        let s = scalars[i]
        if s == delimiter {
            row.append(trimmed(field))
            field = ""
            i += 1 // the caller (main loop) consumes the delimiter
            phase = .fieldStart
            return
        }
        if s == quote {
            if lenient {
                warnings.append(warning(.quoteInUnquotedField, at: i))
                field.unicodeScalars.append(s)
                i += 1
            } else {
                error = error(.quoteInUnquotedField, at: i)
            }
            return
        }
        if s == "\n" {
            row.append(trimmed(field))
            consumeLF()
            emitRow()
            field = ""
            phase = .fieldStart
            return
        }
        if s == "\r" {
            if i + 1 < scalars.count, scalars[i + 1] == "\n" {
                row.append(trimmed(field))
                consumeCRLF()
                emitRow()
                field = ""
                phase = .fieldStart
            } else if dialect.recordEnd == .cr {
                row.append(trimmed(field))
                consumeCR()
                emitRow()
                field = ""
                phase = .fieldStart
            } else if lenient {
                warnings.append(warning(.bareCarriageReturn, at: i))
                row.append(trimmed(field))
                consumeCR()
                emitRow()
                field = ""
                phase = .fieldStart
            } else {
                error = error(.bareCarriageReturn, at: i)
            }
            return
        }
        field.unicodeScalars.append(s)
        i += 1
    }

    // MARK: - Quoted field (mirrors parseQuotedField)

    func stepQuoted() {
        let s = scalars[i]
        if s == quote {
            i += 1
            if i < scalars.count, scalars[i] == quote {
                field.unicodeScalars.append(quote)
                i += 1
            } else {
                phase = .afterClosingQuote
            }
            return
        }
        if s == "\n" {
            field.unicodeScalars.append(s)
            consumeLF()
            return
        }
        if s == "\r" {
            if i + 1 < scalars.count, scalars[i + 1] == "\n" {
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
            return
        }
        field.unicodeScalars.append(s)
        i += 1
    }

    // MARK: - After a closing quote (mirrors finishField)

    func stepAfterClosingQuote() {
        // (A field that ends at EOF after its closing quote is emitted by
        // `flushEOF`, which runs after the last buffered scalar.)
        let s = scalars[i]
        if s == delimiter {
            row.append(field)
            field = ""
            i += 1
            phase = .fieldStart
            return
        }
        if s == "\n" {
            row.append(field)
            consumeLF()
            emitRow()
            field = ""
            phase = .fieldStart
            return
        }
        if s == "\r" {
            if i + 1 < scalars.count, scalars[i + 1] == "\n" {
                row.append(field)
                consumeCRLF()
                emitRow()
                field = ""
                phase = .fieldStart
            } else if dialect.recordEnd == .cr {
                row.append(field)
                consumeCR()
                emitRow()
                field = ""
                phase = .fieldStart
            } else if lenient {
                warnings.append(warning(.bareCarriageReturn, at: i))
                row.append(field)
                consumeCR()
                emitRow()
                field = ""
                phase = .fieldStart
            } else {
                error = error(.bareCarriageReturn, at: i)
            }
            return
        }
        // Some other scalar: text after the closing quote.
        if lenient {
            warnings.append(warning(.textAfterClosingQuote, at: i))
            phase = .textAfterQuote
        } else {
            error = error(.textAfterClosingQuote, at: i)
        }
    }

    // MARK: - Text after a closing quote (lenient finishField loop)

    func stepTextAfterQuote() {
        let t = scalars[i]
        if t == delimiter {
            row.append(field)
            field = ""
            i += 1
            phase = .fieldStart
            return
        }
        if t == "\n" {
            row.append(field)
            consumeLF()
            emitRow()
            field = ""
            phase = .fieldStart
            return
        }
        if t == "\r" {
            if i + 1 < scalars.count, scalars[i + 1] == "\n" {
                row.append(field)
                consumeCRLF()
                emitRow()
                field = ""
                phase = .fieldStart
            } else {
                warnings.append(warning(.bareCarriageReturn, at: i))
                row.append(field)
                consumeCR()
                emitRow()
                field = ""
                phase = .fieldStart
            }
            return
        }
        field.unicodeScalars.append(t)
        i += 1
    }
}

// MARK: - Row length limit

extension CSVStreamParser {
    /// Stops the parse with `limitExceeded` when the scalars parsed so far
    /// in the current row (its record end excluded) outnumber the dialect's
    /// `maxRowLength`. Called after every scalar, so the result does not
    /// depend on how the input is split into chunks.
    func enforceRowLimit() {
        guard error == nil, let limit = dialect.maxRowLength else { return }
        guard i - rowStart > limit else { return }
        let offset = rowStart < byteOffset.count ? byteOffset[rowStart] : (byteOffset.last ?? 0)
        error = CSVError(
            kind: .limitExceeded,
            line: rowLine,
            column: rowStart - rowLineStart + 1,
            byteOffset: offset,
            message: "row is longer than maxRowLength (\(limit) scalars)"
        )
    }
}
