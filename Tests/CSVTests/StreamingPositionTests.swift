import Foundation
import XCTest
@testable import CSV

/// Errors and warnings from the streaming reader carry the same positions
/// as the batch reader's, whatever the chunk size.
final class StreamingPositionTests: XCTestCase {
    func stream(_ bytes: [UInt8], _ dialect: Dialect, chunk: Int) -> CSVStreamParser {
        let parser = CSVStreamParser(dialect: dialect) { _ in }
        var k = 0
        while k < bytes.count {
            parser.feed(Data(bytes[k..<min(bytes.count, k + chunk)]))
            k += chunk
        }
        parser.finish()
        return parser
    }

    func testErrorPositionsMatchBatchAtEveryChunkSize() {
        let inputs = ["a,b\r\nc,d\"x\r\n", "a\nb\n\"c", "a,b\nc\n", "h\n\"q\"x\n", "a\r\nb\rc\n"]
        for text in inputs {
            let bytes = Array(text.utf8)
            var batch: CSVError?
            do { _ = try CSV.parse(text) } catch { batch = error as? CSVError }
            XCTAssertNotNil(batch, text)
            for chunk in 1...bytes.count {
                XCTAssertEqual(stream(bytes, Dialect(), chunk: chunk).error, batch, "\(text) chunk \(chunk)")
            }
        }
    }

    func testWarningPositionsMatchBatchAtEveryChunkSize() throws {
        var lenient = Dialect()
        lenient.lenient = true
        let text = "a,b\r\nc,d\"x\r\n\"e\"f,g\r\nh\ri,j\r\n\"k"
        let bytes = Array(text.utf8)
        let batch = try CSV.parseWithWarnings(text, dialect: lenient).warnings
        XCTAssertFalse(batch.isEmpty)
        for chunk in 1...bytes.count {
            XCTAssertEqual(stream(bytes, lenient, chunk: chunk).warnings, batch, "chunk \(chunk)")
        }
    }
}

extension StreamingPositionTests {
    /// An error at end of input points just past the last byte, even when
    /// the last character takes several bytes.
    func testEndOfInputOffsetCountsEveryByteOfTheLastCharacter() {
        let text = "a\n\"\u{E9}\u{1F600}"
        let bytes = Array(text.utf8)
        XCTAssertThrowsError(try CSV.parse(text)) { e in
            XCTAssertEqual((e as? CSVError)?.byteOffset, bytes.count)
        }
        for chunk in 1...bytes.count {
            XCTAssertEqual(stream(bytes, Dialect(), chunk: chunk).error?.byteOffset, bytes.count, "chunk \(chunk)")
        }
    }
}
