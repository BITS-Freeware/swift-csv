import Foundation
import XCTest
@testable import CSV

/// A small deterministic RNG so the round-trip test is reproducible.
private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// M4: the writer quotes only when needed, doubles quotes, writes the
/// dialect's record end, and never produces output its own strict reader
/// rejects. The core check is `read(write(table)) == table`.
final class WriterTests: XCTestCase {
    // MARK: - Basic quoting

    func testPlainFieldsAreUnquoted() {
        let data = CSV.write(header: ["a", "b"], rows: [["1", "2"]], dialect: Dialect(recordEnd: .lf))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a,b\n1,2\n")
    }

    func testTrailingRecordEnd() {
        // The record end is written after every row, including the last, so
        // that a final row of all-empty fields is not lost on round-trip.
        let data = CSV.write(header: ["a"], rows: [["1"], ["2"]], dialect: Dialect(recordEnd: .lf))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a\n1\n2\n")
    }

    func testDelimiterIsQuoted() {
        let data = CSV.write(header: ["a"], rows: [["x,y"]], dialect: Dialect(recordEnd: .lf))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a\n\"x,y\"\n")
    }

    func testQuoteIsDoubled() {
        let data = CSV.write(header: ["a"], rows: [["say \"hi\""]], dialect: Dialect(recordEnd: .lf))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a\n\"say \"\"hi\"\"\"\n")
    }

    func testLineBreaksAreQuoted() {
        let data = CSV.write(header: ["a"], rows: [["a\nb"], ["c\rd"], ["e\r\nf"]], dialect: Dialect(recordEnd: .lf))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a\n\"a\nb\"\n\"c\rd\"\n\"e\r\nf\"\n")
    }

    func testAlwaysQuoteQuotesEveryField() {
        let data = CSV.write(header: ["a"], rows: [["1"]], dialect: Dialect(recordEnd: .lf), alwaysQuote: true)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"a\"\n\"1\"\n")
    }

    func testEmptyFieldIsUnquoted() {
        let data = CSV.write(header: ["a", "b"], rows: [["", "x"]], dialect: Dialect(recordEnd: .lf))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a,b\n,x\n")
    }

    func testNonASCIIIsUnquoted() {
        let data = CSV.write(header: ["a"], rows: [["héllo", "日本語"]], dialect: Dialect(recordEnd: .lf))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a\nhéllo,日本語\n")
    }

    func testCRDialectUsesCRRecordEnd() {
        let data = CSV.write(header: ["a"], rows: [["1"]], dialect: Dialect(recordEnd: .cr))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a\r1\r")
    }

    // MARK: - Round-trip: read(write(table)) == table

    /// The field alphabet exercises every quoting case: quotes, the
    /// delimiter, CR, LF, CRLF, empty, and non-ASCII text.
    private static let fieldAlphabet: [String] = [
        "", "plain", "with space", "x,y", "say \"hi\"", "a\nb", "c\rd",
        "e\r\nf",        "héllo", "日本語", "emoji 🎉", "tab\there", "quote\"at end",
        "start\"quote", "delim,quote\"", "multi\nline\r\nwith\rcr", "it's"
    ]

    private static func randomTable(rows: Int, cols: Int, rng: inout SplitMix64) -> (header: [String], rows: [[String]]) {
        let header = (0..<cols).map { _ in Self.fieldAlphabet[Int(rng.next() % UInt64(Self.fieldAlphabet.count))] }
        // Make header names non-empty and unique so the strict table reader
        // accepts them (empty or duplicate header names are errors).
        var seen = Set<String>()
        let uniqueHeader = header.enumerated().map { idx, name in
            var candidate = name.isEmpty ? "_h\(idx)" : name
            while seen.contains(candidate) { candidate += "_\(seen.count)" }
            seen.insert(candidate)
            return candidate
        }
        let rows = (0..<rows).map { _ in
            (0..<cols).map { _ in Self.fieldAlphabet[Int(rng.next() % UInt64(Self.fieldAlphabet.count))] }
        }
        return (uniqueHeader, rows)
    }

    func testRoundTripAcrossDialects() throws {
        let dialects: [Dialect] = [
            Dialect(recordEnd: .crlf),
            Dialect(recordEnd: .lf),
            Dialect(recordEnd: .cr),
            Dialect(delimiter: ";", recordEnd: .lf),
            Dialect(delimiter: "\t", quote: "'", recordEnd: .crlf)
        ]
        var rng = SplitMix64(seed: 0x1234_5678)
        let perDialect = 1000
        for dialect in dialects {
            for _ in 0..<perDialect {
                let (header, rows) = Self.randomTable(rows: Int(rng.next() % 5) + 1, cols: Int(rng.next() % 4) + 1, rng: &rng)
                let data = CSV.write(header: header, rows: rows, dialect: dialect)
                let table = try CSV.parseTable(data, dialect: dialect)
                XCTAssertEqual(table.header, header, "header mismatch for \(dialect.recordEnd)")
                XCTAssertEqual(table.rows.map { $0.fields }, rows, "rows mismatch for \(dialect.recordEnd)")
                XCTAssertTrue(table.warnings.isEmpty, "unexpected warnings for \(dialect.recordEnd)")
            }
        }
    }

    func testRoundTripAlwaysQuote() throws {
        let dialect = Dialect(recordEnd: .lf)
        var rng = SplitMix64(seed: 0xCAFEBABE)
        for _ in 0..<200 {
            let (header, rows) = Self.randomTable(rows: Int(rng.next() % 4) + 1, cols: Int(rng.next() % 3) + 1, rng: &rng)
            let data = CSV.write(header: header, rows: rows, dialect: dialect, alwaysQuote: true)
            let table = try CSV.parseTable(data, dialect: dialect)
            XCTAssertEqual(table.header, header)
            XCTAssertEqual(table.rows.map { $0.fields }, rows)
        }
    }

    func testRoundTripTableValue() throws {
        let dialect = Dialect(recordEnd: .crlf)
        let table = try CSV.parseTable("a,b\n1,2\n3,4", dialect: dialect)
        let data = CSV.write(table, dialect: dialect)
        let again = try CSV.parseTable(data, dialect: dialect)
        XCTAssertEqual(again.header, table.header)
        XCTAssertEqual(again.rows.map { $0.fields }, table.rows.map { $0.fields })
    }
}
