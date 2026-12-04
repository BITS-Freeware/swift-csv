import Foundation

// MARK: - UTF-8 decoding

extension CSVStreamParser {
    /// Decodes `data` (appended to any pending bytes) into the scalar
    /// buffer, keeping an incomplete trailing multi-byte sequence pending.
    /// Ill-formed UTF-8 (by the same rules as the batch reader) stops the
    /// decode and records its byte offset in `utf8FailureByte`.
    func decode(_ data: Data) {
        var bytes = pendingBytes
        let base = pendingStartByte
        bytes.append(contentsOf: data)
        pendingBytes = []
        // Absolute offset of the next undecoded byte.
        pendingStartByte = base + bytes.count

        var idx = 0
        let count = bytes.count
        defer { peakBufferedScalars = max(peakBufferedScalars, scalars.count) }
        while idx < count {
            let lead = bytes[idx]
            if lead < 0x80 {
                // ASCII fast path: the byte is its own scalar.
                scalars.append(Unicode.Scalar(lead))
                byteOffset.append(base + idx)
                idx += 1
                continue
            }
            let len: Int
            switch CSV.checkUTF8(bytes, at: idx) {
            case .valid(let n):
                len = n
            case .incomplete:
                // A well-formed prefix at the end: hold it back.
                pendingBytes = Array(bytes[idx...])
                pendingStartByte = base + idx
                return
            case .invalid:
                utf8FailureByte = base + idx
                return
            }
            var value: UInt32
            switch len {
            case 2:
                value = UInt32(lead & 0x1F) << 6
            case 3:
                value = UInt32(lead & 0x0F) << 12
            default:
                value = UInt32(lead & 0x07) << 18
            }
            for j in 1..<len {
                value |= UInt32(bytes[idx + j] & 0x3F) << (6 * UInt32(len - 1 - j))
            }
            guard let s = Unicode.Scalar(value) else {
                // Unreachable for a sequence checkUTF8 accepted.
                utf8FailureByte = base + idx
                return
            }
            scalars.append(s)
            byteOffset.append(base + idx)
            idx += len
        }
    }

    /// Stops the parse with `invalidUTF8` at byte `offset`. The line and
    /// column are those of the position just after the last buffered
    /// scalar (the parse cursor holds back at most one lookahead scalar).
    func failUTF8(atByte offset: Int) {
        var ln = line
        var ls = lineStart
        var k = i
        while k < scalars.count {
            let s = scalars[k]
            k += 1
            let crlf = s == "\r" && k < scalars.count && scalars[k] == "\n"
            if s == "\n" || (s == "\r" && !crlf) {
                ln += 1
                ls = k
            }
        }
        error = CSVError(kind: .invalidUTF8, line: ln, column: scalars.count - ls + 1, byteOffset: offset)
    }
}
