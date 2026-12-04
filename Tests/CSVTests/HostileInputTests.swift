import Foundation
import XCTest
@testable import CSV

/// Regression tests for the audit findings: memory limits, round-trip holes,
/// strict UTF-8 in the decoder, early abort, and formula injection.
final class HostileInputTests: XCTestCase {
    // MARK: - Streaming memory limit

    func testHugeUnclosedQuotedFieldStopsAtRowLimit() {
        var dialect = Dialect()
        dialect.maxRowLength = 1_000
        let parser = CSVStreamParser(dialect: dialect) { _ in }
        parser.feed(Data("a,\"".utf8))
        let chunk = Data(repeating: UInt8(ascii: "x"), count: 100)
        for _ in 0..<50 where parser.error == nil { parser.feed(chunk) }
        XCTAssertEqual(parser.error?.kind, .limitExceeded)
        XCTAssertEqual(parser.error?.line, 1)
        XCTAssertEqual(parser.error?.column, 1)
        // Once failed, the parser ignores further input.
        parser.feed(chunk)
        parser.finish()
        XCTAssertEqual(parser.error?.kind, .limitExceeded)
    }

    func testManyShortRowsAreNotLimited() {
        var dialect = Dialect()
        dialect.maxRowLength = 20
        var count = 0
        let parser = CSVStreamParser(dialect: dialect) { _ in count += 1 }
        let text = String(repeating: "abc,def\r\n", count: 500)
        parser.feed(Data(text.utf8))
        parser.finish()
        XCTAssertNil(parser.error)
        XCTAssertEqual(count, 500)
    }

    func testRowLimitIsCheckedAtFinish() {
        var dialect = Dialect()
        dialect.maxRowLength = 5
        let parser = CSVStreamParser(dialect: dialect) { _ in }
        parser.feed(Data("abcdefgh".utf8))
        parser.finish()
        XCTAssertEqual(parser.error?.kind, .limitExceeded)
    }

    func testRowLimitTripsOnARowCompletedInsideOneChunk() {
        var dialect = Dialect()
        dialect.maxRowLength = 10
        var rows: [[String]] = []
        let parser = CSVStreamParser(dialect: dialect) { rows.append($0) }
        parser.feed(Data((String(repeating: "x", count: 100) + "\r\nb\r\n").utf8))
        parser.finish()
        XCTAssertEqual(parser.error?.kind, .limitExceeded)
        XCTAssertEqual(parser.error?.line, 1)
        XCTAssertEqual(parser.error?.column, 1)
        XCTAssertEqual(rows, [])
    }

    func testRowLimitDoesNotDependOnChunkSize() {
        let inputs = [
            "abc\r\nd\r\n", "abcd\r\ne\r\n", "a,b\r\n\"cd\"\r\n", "ab\r\n\"x\r\nyz\"\r\n",
            "abc\nabcd\n", "\u{FEFF}abc\r\n", "abc",
        ]
        for text in inputs {
            for limit in 1...6 {
                var dialect = Dialect(bom: .strip)
                dialect.maxRowLength = limit
                let bytes = Array(text.utf8)
                let whole = Drive.stream(bytes, dialect) { _ in bytes.count }
                for size in 1...4 {
                    let split = Drive.stream(bytes, dialect) { _ in size }
                    XCTAssertEqual(split.error, whole.error, "\(text) limit \(limit) size \(size)")
                    XCTAssertEqual(split.rows, whole.rows, "\(text) limit \(limit) size \(size)")
                }
            }
        }
    }

    func testRowLimitCountsTheRowNotItsRecordEnd() {
        var dialect = Dialect()
        dialect.maxRowLength = 3
        let bytes = Array("abc\r\nd\r\n".utf8)
        for size in [1, 2, bytes.count] {
            let r = Drive.stream(bytes, dialect) { _ in size }
            XCTAssertNil(r.error, "size \(size)")
            XCTAssertEqual(r.rows, [["abc"], ["d"]])
        }
    }

    func testOneLargeChunkIsDecodedInSlices() {
        let parser = CSVStreamParser(dialect: Dialect()) { _ in }
        let text = String(repeating: "abc,def\r\n", count: 100_000)
        parser.feed(Data(text.utf8))
        parser.finish()
        XCTAssertNil(parser.error)
        XCTAssertLessThanOrEqual(parser.peakBufferedScalars, CSVStreamParser.sliceSize + 16)
    }

    func testSliceBoundaryInsideAMultiByteScalarMatchesBatch() {
        // 65,535 ASCII bytes put the next two-byte scalar across the slice edge.
        let text = String(repeating: "a", count: CSVStreamParser.sliceSize - 1) + "\u{E9},\"x\u{E9}\r\ny\"\r\n"
        let bytes = Array(text.utf8)
        var dialect = Dialect()
        dialect.maxRowLength = nil
        XCTAssertNil(Drive.mismatch(bytes, dialect) { _ in bytes.count })
        let bad = Array(String(repeating: "a", count: CSVStreamParser.sliceSize - 1).utf8) + [0xC3, 0x28]
        let r = Drive.stream(bad, dialect) { _ in bad.count }
        XCTAssertEqual(r.error?.kind, .invalidUTF8)
        XCTAssertEqual(r.error?.byteOffset, CSVStreamParser.sliceSize - 1)
    }

    func testInvalidRowLimitIsAnInvalidDialect() {
        var dialect = Dialect()
        dialect.maxRowLength = 0
        XCTAssertThrowsError(try CSV.parse("a", dialect: dialect)) { e in
            XCTAssertEqual((e as? CSVError)?.kind, .invalidDialect)
        }
    }

    func testNilLimitDisablesIt() {
        var dialect = Dialect()
        dialect.maxRowLength = nil
        var rows: [[String]] = []
        let parser = CSVStreamParser(dialect: dialect) { rows.append($0) }
        parser.feed(Data(String(repeating: "x", count: 10_000).utf8))
        parser.finish()
        XCTAssertNil(parser.error)
        XCTAssertEqual(rows.first?.first?.count, 10_000)
    }

    // MARK: - Writer round-trip holes

    func testLeadingBOMFieldRoundTrips() throws {
        let rows = [["\u{FEFF}x", "y"]]
        let data = CSV.write(header: [], rows: rows)
        XCTAssertEqual(try CSV.parse(data), rows)
    }

    func testTrimDialectRoundTripsSurroundingWhitespace() throws {
        var dialect = Dialect()
        dialect.trim = true
        let rows = [[" a ", "b"], ["\tc", "d\t"], ["  ", "e"]]
        let data = CSV.write(header: [], rows: rows, dialect: dialect)
        XCTAssertEqual(try CSV.parse(data, dialect: dialect), rows)
    }

    func testPlainFieldsStayUnquotedWithTrimOff() {
        let data = CSV.write(header: [], rows: [[" a ", "b"]])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), " a ,b\r\n")
    }

    // MARK: - Decoder UTF-8

    private struct Person: Codable, Equatable { let name: String }

    func testDecoderRejectsInvalidUTF8LikeParse() {
        let bytes = Data("name\r\n".utf8) + Data([0x61, 0xFF, 0x62])
        XCTAssertThrowsError(try CSV.parse(bytes))
        XCTAssertThrowsError(try CSVDecoder().decode(Person.self, from: bytes)) { e in
            XCTAssertEqual((e as? CSVError)?.kind, .invalidUTF8)
        }
    }

    func testDecoderStillDecodesValidData() throws {
        let people = try CSVDecoder().decode(Person.self, from: Data("name\r\nalice\r\n".utf8))
        XCTAssertEqual(people, [Person(name: "alice")])
    }

    // MARK: - Formula injection

    private struct Cell: Codable, Equatable { let text: String }

    func testFormulaCellsAreWrittenVerbatimByDefault() throws {
        let out = try CSVEncoder().encode([Cell(text: "=1+1")])
        XCTAssertEqual(String(decoding: out, as: UTF8.self), "text\r\n=1+1\r\n")
    }

    func testSanitizerPrefixesFormulaCells() throws {
        let enc = CSVEncoder(sanitizeFormulas: true)
        for bad in ["=1+1", "+cmd", "-cmd", "@SUM(A1)", "\tx", "=cmd|' /C calc'!A0"] {
            let out = String(decoding: try enc.encode([Cell(text: bad)]), as: UTF8.self)
            XCTAssertTrue(out.contains("'" + bad), "\(bad) not defused: \(out)")
        }
    }

    func testSanitizerLeavesNumbersAndPlainTextAlone() throws {
        let enc = CSVEncoder(sanitizeFormulas: true)
        for ok in ["-5", "+1.5", "hello", "a=b", ""] {
            let out = String(decoding: try enc.encode([Cell(text: ok)]), as: UTF8.self)
            XCTAssertEqual(out, "text\r\n\(ok)\r\n")
        }
    }

    func testSanitizerPrefixesSignedWordsThatDoubleParses() throws {
        let enc = CSVEncoder(sanitizeFormulas: true)
        for bad in ["-inf", "+inf", "-nan", "+infinity", "-INF", "-0x1p3", "+nan(0x1)", "-1e", "-.", "+"] {
            let out = String(decoding: try enc.encode([Cell(text: bad)]), as: UTF8.self)
            XCTAssertEqual(out, "text\r\n'\(bad)\r\n", bad)
        }
        for ok in ["-0", "+12", "-1.25", "-.5", "+5.", "-1e5", "+2.5E-3"] {
            let out = String(decoding: try enc.encode([Cell(text: ok)]), as: UTF8.self)
            XCTAssertEqual(out, "text\r\n\(ok)\r\n", ok)
        }
    }

    // MARK: - Non-finite doubles

    private struct Num: Codable, Equatable { let x: Double }

    func testNonFiniteDoublesRoundTrip() throws {
        let values = [Num(x: .infinity), Num(x: -.infinity)]
        let data = try CSVEncoder().encode(values)
        XCTAssertEqual(try CSVDecoder().decode(Num.self, from: data), values)
        let nan = try CSVDecoder().decode(Num.self, from: try CSVEncoder().encode([Num(x: .nan)]))
        XCTAssertTrue(nan[0].x.isNaN)
    }

    // MARK: - Early abort and errors from the read entry points

    private struct Stop: Error {}

    func testThrowingRowCallbackAbortsReadFromFileHandle() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("swift-csv-\(UUID().uuidString).csv")
        try Data(String(repeating: "a,b\r\n", count: 1_000).utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        var seen = 0
        XCTAssertThrowsError(try CSVStreamParser.read(url: url, chunkSize: 16) { _ in
            seen += 1
            if seen == 3 { throw Stop() }
        }) { XCTAssertTrue($0 is Stop) }
        XCTAssertEqual(seen, 3)
    }

    func testReadingAMissingFileThrows() {
        let url = URL(fileURLWithPath: "/nonexistent-swift-csv-test/x.csv")
        XCTAssertThrowsError(try CSVStreamParser.read(url: url) { _ in })
    }

    func testAsyncReadThrowsParseErrorAndCallbackError() async throws {
        struct Chunks: AsyncSequence {
            typealias Element = Data
            let chunks: [Data]
            struct It: AsyncIteratorProtocol {
                var chunks: [Data]
                mutating func next() async -> Data? { chunks.isEmpty ? nil : chunks.removeFirst() }
            }
            func makeAsyncIterator() -> It { It(chunks: chunks) }
        }
        do {
            try await CSVStreamParser.read(from: Chunks(chunks: [Data("a\"b\r\n".utf8), Data("c\r\n".utf8)])) { _ in }
            XCTFail("expected a parse error")
        } catch let e as CSVError {
            XCTAssertEqual(e.kind, .quoteInUnquotedField)
        }
        do {
            try await CSVStreamParser.read(from: Chunks(chunks: [Data("a\r\n".utf8)])) { _ in throw Stop() }
            XCTFail("expected Stop")
        } catch {
            XCTAssertTrue(error is Stop)
        }
    }

    // MARK: - Sendable

    func testPublicValueTypesAreSendable() {
        func needsSendable<T: Sendable>(_: T.Type) {}
        needsSendable(Dialect.self)
        needsSendable(CSVError.self)
        needsSendable(CSVWarning.self)
        needsSendable(CSV.Table.self)
        needsSendable(Row.self)
        needsSendable(CSVDecoder.self)
        needsSendable(CSVEncoder.self)
    }
}

extension HostileInputTests {
    /// A U+FEFF delimiter or quote at the start of the output would be
    /// read back as a byte order mark, so such a dialect is invalid.
    func testByteOrderMarkCannotBeTheDelimiterOrQuote() {
        for d in [Dialect(delimiter: "\u{FEFF}"), Dialect(quote: "\u{FEFF}")] {
            XCTAssertThrowsError(try CSV.parse("a", dialect: d)) { e in
                XCTAssertEqual((e as? CSVError)?.kind, .invalidDialect)
            }
            XCTAssertEqual(CSVStreamParser(dialect: d) { _ in }.error?.kind, .invalidDialect)
        }
    }
}
