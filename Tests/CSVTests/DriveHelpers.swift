import Foundation
@testable import CSV

/// Helpers on the suite's seeded `SplitMix64` (WriterTests.swift).
extension SplitMix64 {
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func pick<T>(_ xs: [T]) -> T { xs[below(xs.count)] }
    mutating func chance(_ percent: Int) -> Bool { below(100) < percent }
}

/// Shared helpers for driving both readers over the same bytes.
enum Drive {
    /// Pieces that stress quoting, record ends, BOMs and non-ASCII text.
    static let pieces = [
        "a", "b", "x y", "", ",", ";", "|", "\t", " ", "\"", "'", "\"\"", "\r", "\n", "\r\n",
        "\u{E9}", "\u{65}\u{301}", "\u{65E5}", "\u{1F600}", "\u{FEFF}", "\u{0663}", "\u{200B}", "=1+1", "-5",
    ]

    static func randomField(_ rng: inout SplitMix64) -> String {
        var s = ""
        for _ in 0..<rng.below(5) { s += rng.pick(pieces) }
        return s
    }

    static func randomDialect(_ rng: inout SplitMix64) -> Dialect {
        var d = Dialect()
        d.delimiter = rng.pick([",", ";", "\t", "|"])
        d.quote = rng.pick(["\"", "'"])
        d.recordEnd = rng.pick([.crlf, .lf, .cr])
        d.bom = rng.pick([.reject, .strip, .stripWithWarning])
        d.trim = rng.chance(30)
        d.lenient = rng.chance(30)
        return d
    }

    /// Feeds `bytes` to a streaming parser in chunks chosen by `sizes`.
    static func stream(_ bytes: [UInt8], _ dialect: Dialect, sizes: (Int) -> Int)
        -> (rows: [[String]], error: CSVError?, warnings: [CSVWarning]) {
        var rows: [[String]] = []
        let parser = CSVStreamParser(dialect: dialect) { rows.append($0) }
        var k = 0
        while k < bytes.count {
            let n = max(1, sizes(k))
            parser.feed(Data(bytes[k..<min(bytes.count, k + n)]))
            k += n
        }
        parser.finish()
        return (rows, parser.error, parser.warnings)
    }

    /// The batch result, or its error.
    static func batch(_ bytes: [UInt8], _ dialect: Dialect) -> Result<CSV.ParseResult, CSVError> {
        do { return .success(try CSV.parseWithWarnings(Data(bytes), dialect: dialect)) } catch let e as CSVError {
            return .failure(e)
        } catch {
            return .failure(CSVError(kind: .notImplemented))
        }
    }

    /// Checks that a streamed result agrees with the batch result for the
    /// same bytes. Returns a description of the first difference.
    static func mismatch(_ bytes: [UInt8], _ dialect: Dialect, sizes: (Int) -> Int) -> String? {
        let s = stream(bytes, dialect, sizes: sizes)
        switch batch(bytes, dialect) {
        case .success(let b):
            if let e = s.error { return "stream failed (\(e)) where batch parsed" }
            if s.rows != b.rows { return "rows differ: \(s.rows) vs \(b.rows)" }
            if s.warnings != b.warnings { return "warnings differ: \(s.warnings) vs \(b.warnings)" }
        case .failure(let e) where e.kind == .invalidUTF8:
            // The stream reports the first error in input order, which may
            // be a CSV error before the bad bytes; it must report one.
            if s.error == nil { return "stream accepted ill-formed UTF-8" }
        case .failure(let e):
            if s.error != e { return "errors differ: \(String(describing: s.error)) vs \(e)" }
        }
        return nil
    }
}
