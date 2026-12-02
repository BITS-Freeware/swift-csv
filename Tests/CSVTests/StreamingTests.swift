import Foundation
import XCTest
@testable import CSV

/// Runs the streaming parser with the given chunk size and returns the rows,
/// the error (if any) and the warnings it recorded.
private func streamParse(_ data: Data, dialect: Dialect, chunk: Int) -> (rows: [[String]], error: CSVError?, warnings: [CSVWarning]) {
    var rows: [[String]] = []
    let parser = CSVStreamParser(dialect: dialect) { row in rows.append(row) }
    if chunk <= 0 {
        parser.feed(data)
    } else {
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunk, data.count)
            parser.feed(data.subdata(in: offset..<end))
            offset = end
        }
    }
    parser.finish()
    return (rows, parser.error, parser.warnings)
}

final class StreamingTests: XCTestCase {
    // MARK: - Equivalence with the batch parser

    /// The core M5 guarantee: every suite case, fed one byte at a time (so
    /// every byte boundary is a chunk boundary), produces exactly the rows
    /// the batch parser produces.
    func testEverySuiteCaseSplitAtEveryByteBoundary() throws {
        let cases = try SpectrumHarness.loadAll()
        XCTAssertFalse(cases.isEmpty, "expected at least one suite case")
        for c in cases {
            let streamed = streamParse(c.csvData, dialect: Dialect(), chunk: 1)
            if let batchError = batchErrorKind(c.csvData) {
                // A case that is not valid strict CSV: the streaming parser
                // must fail with the same error kind as the batch parser.
                XCTAssertEqual(streamed.error?.kind, batchError,
                               "\(c.name): streaming error kind differs from batch")
                continue
            }
            XCTAssertNil(streamed.error, "\(c.name): unexpected streaming error")
            let batch = try CSV.parse(c.csvData)
            XCTAssertEqual(streamed.rows, batch, "\(c.name): streaming rows differ from batch at 1-byte chunks")
        }
    }

    /// The same guarantee at a handful of other chunk sizes, to exercise
    /// multi-byte and CRLF splits at non-trivial boundaries.
    func testSuiteCasesAtVariousChunkSizes() throws {
        let cases = try SpectrumHarness.loadAll()
        for c in cases {
            if let batchError = batchErrorKind(c.csvData) {
                for chunk in [2, 3, 5, 7, 64] {
                    let streamed = streamParse(c.csvData, dialect: Dialect(), chunk: chunk)
                    XCTAssertEqual(streamed.error?.kind, batchError,
                                   "\(c.name) chunk \(chunk): error kind differs from batch")
                }
                continue
            }
            let batch = try CSV.parse(c.csvData)
            for chunk in [2, 3, 5, 7, 64] {
                let streamed = streamParse(c.csvData, dialect: Dialect(), chunk: chunk)
                XCTAssertNil(streamed.error, "\(c.name) chunk \(chunk): unexpected error")
                XCTAssertEqual(streamed.rows, batch, "\(c.name) chunk \(chunk): rows differ")
            }
        }
    }

    // MARK: - Splits at specific tricky boundaries

    func testMultiByteCharSplitAcrossBoundary() {
        // "héllo" — the é is 2 bytes (0xC3 0xA9). Split right inside it.
        let text = "a\nhéllo\n"
        let data = Data(text.utf8)
        let batch = try! CSV.parse(data)
        // Find the byte offset of the é's second byte and split there.
        let bytes = [UInt8](data)
        let splitAt = bytes.firstIndex(of: 0xA9)!
        var rows: [[String]] = []
        let parser = CSVStreamParser(dialect: Dialect()) { row in rows.append(row) }
        parser.feed(data.subdata(in: 0..<splitAt))
        parser.feed(data.subdata(in: splitAt..<data.count))
        parser.finish()
        XCTAssertEqual(rows, batch)
    }

    func testQuotedFieldSplitAcrossBoundary() {
        // Two single-field quoted rows: the quoted field is split across
        // every possible chunk boundary.
        let text = "\"a,b\"\r\n\"e,f\"\r\n"
        let data = Data(text.utf8)
        let batch = try! CSV.parse(data)
        for chunk in 1...data.count {
            let streamed = streamParse(data, dialect: Dialect(), chunk: chunk)
            XCTAssertEqual(streamed.rows, batch, "chunk \(chunk) differs")
        }
    }

    func testCrlfSplitAcrossBoundary() {
        let text = "a,b\r\nc,d\r\n"
        let data = Data(text.utf8)
        let batch = try! CSV.parse(data)
        // Split between the CR and the LF of the first record end.
        let bytes = [UInt8](data)
        let crIdx = bytes.firstIndex(of: 0x0D)!
        var rows: [[String]] = []
        let parser = CSVStreamParser(dialect: Dialect()) { row in rows.append(row) }
        parser.feed(data.subdata(in: 0..<crIdx))
        parser.feed(data.subdata(in: crIdx..<data.count))
        parser.finish()
        XCTAssertEqual(rows, batch)
    }

    func testDoubledQuoteSplitAcrossBoundary() {
        let text = "\"a\"\"b\"\r\n"
        let data = Data(text.utf8)
        let batch = try! CSV.parse(data)
        for chunk in 1...data.count {
            let streamed = streamParse(data, dialect: Dialect(), chunk: chunk)
            XCTAssertEqual(streamed.rows, batch, "chunk \(chunk) differs")
        }
    }

    // MARK: - Round trip through the writer

    func testStreamingRoundTripSeededTables() {
        var rng = SplitMix64(seed: 0x5EED)
        for _ in 0..<50 {
            let table = WriterTests.randomTable(rows: Int(rng.next() % 5) + 1, cols: Int(rng.next() % 4) + 1, rng: &rng)
            let data = CSV.write(header: table.header, rows: table.rows)
            let streamed = streamParse(data, dialect: Dialect(), chunk: 3)
            XCTAssertNil(streamed.error)
            XCTAssertEqual(streamed.rows.first, table.header)
            XCTAssertEqual(Array(streamed.rows.dropFirst()), table.rows)
        }
    }

    // MARK: - Error / warning equivalence

    func testStreamingErrorMatchesBatch() {
        // A quote in an unquoted field.
        let text = "a,b\r\nc\"d,e\r\n"
        let data = Data(text.utf8)
        let batchError = batchErrorKind(data)
        let streamed = streamParse(data, dialect: Dialect(), chunk: 1)
        XCTAssertEqual(streamed.error?.kind, batchError)
    }

    private func batchErrorKind(_ data: Data) -> CSVError.Kind? {
        do {
            _ = try CSV.parse(data)
            return nil
        } catch let e as CSVError {
            return e.kind
        } catch {
            return nil
        }
    }

    func testStreamingLenientWarningsMatchBatch() {
        let text = "a,b\r\nc\"d,e\r\n"
        let data = Data(text.utf8)
        let lenient = Dialect(lenient: true)
        let batch = try! CSV.parseWithWarnings(data, dialect: lenient)
        let streamed = streamParse(data, dialect: lenient, chunk: 1)
        XCTAssertEqual(streamed.rows, batch.rows)
        XCTAssertEqual(streamed.warnings.map { $0.kind }, batch.warnings.map { $0.kind })
    }

    // MARK: - Trailing record end does not start a row

    func testTrailingRecordEndNoSpuriousRow() {
        let data = Data("a,b\n".utf8)
        let streamed = streamParse(data, dialect: Dialect(), chunk: 1)
        XCTAssertEqual(streamed.rows, [["a", "b"]])
    }

    func testEmptyInput() {
        let streamed = streamParse(Data(), dialect: Dialect(), chunk: 1)
        XCTAssertEqual(streamed.rows, [])
    }

    // MARK: - Convenience entry points (URL, FileHandle, AsyncSequence)

    private func makeTempFile(_ text: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("csv-stream-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("data.csv")
        try Data(text.utf8).write(to: url)
        return url
    }

    func testReadURLMatchesBatch() throws {
        let text = "name,age\r\nalice,30\r\nbob,40\r\n"
        let url = try makeTempFile(text)
        defer { try? FileManager.default.removeItem(at: url) }
        let batch = try CSV.parse(Data(text.utf8))
        var rows: [[String]] = []
        try CSVStreamParser.read(url: url, chunkSize: 3) { rows.append($0) }
        XCTAssertEqual(rows, batch)
    }

    func testReadFileHandleMatchesBatch() throws {
        let text = "a,b,c\r\n1,2,3\r\n4,5,6\r\n"
        let url = try makeTempFile(text)
        defer { try? FileManager.default.removeItem(at: url) }
        let batch = try CSV.parse(Data(text.utf8))
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var rows: [[String]] = []
        try CSVStreamParser.read(fileHandle: handle, chunkSize: 5) { rows.append($0) }
        XCTAssertEqual(rows, batch)
    }

    /// A tiny AsyncSequence that yields the given chunks in order.
    private struct ChunkedStream: AsyncSequence {
        typealias Element = Data
        let chunks: [Data]
        func makeAsyncIterator() -> ChunkedIterator { ChunkedIterator(chunks: chunks) }
        struct ChunkedIterator: AsyncIteratorProtocol {
            var chunks: [Data]
            mutating func next() async -> Data? {
                guard !chunks.isEmpty else { return nil }
                return chunks.removeFirst()
            }
        }
    }

    func testReadAsyncSequenceMatchesBatch() async throws {
        let text = "h1,h2\r\nx,y\r\nz,w\r\n"
        let data = Data(text.utf8)
        let batch = try CSV.parse(data)
        // Feed in 4-byte chunks through an async sequence.
        var chunks: [Data] = []
        var offset = 0
        while offset < data.count {
            let end = min(offset + 4, data.count)
            chunks.append(data.subdata(in: offset..<end))
            offset = end
        }
        var rows: [[String]] = []
        try await CSVStreamParser.read(from: ChunkedStream(chunks: chunks)) { rows.append($0) }
        XCTAssertEqual(rows, batch)
    }

    func testReadAsyncSequenceEmpty() async throws {
        var rows: [[String]] = []
        try await CSVStreamParser.read(from: ChunkedStream(chunks: [])) { rows.append($0) }
        XCTAssertEqual(rows, [])
    }
}
