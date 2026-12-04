import Foundation
import XCTest
@testable import CSV

/// Ill-formed UTF-8 (RFC 3629) must be rejected the same way by the batch
/// reader, the streaming reader at every chunk size, and the decoder.
final class UTF8StrictnessTests: XCTestCase {
    /// Each sequence follows a valid header line "a\n".
    static let illFormed: [(String, [UInt8])] = [
        ("stray continuation", [0x80]),
        ("bad continuation", [0xC3, 0x41]),
        ("overlong 2-byte", [0xC0, 0x80]),
        ("overlong 3-byte", [0xE0, 0x80, 0x80]),
        ("overlong 4-byte", [0xF0, 0x80, 0x80, 0x80]),
        ("surrogate", [0xED, 0xA0, 0x80]),
        ("above U+10FFFF", [0xF4, 0x90, 0x80, 0x80]),
        ("lead F5", [0xF5, 0x80, 0x80, 0x80]),
        ("lead FF", [0xFF]),
        ("truncated at EOF", [0xC3]),
        ("truncated 4-byte at EOF", [0xF0, 0x9F, 0x98]),
    ]

    private func streamError(_ bytes: [UInt8], chunk: Int) -> CSVError? {
        let parser = CSVStreamParser(dialect: Dialect()) { _ in }
        var k = 0
        while k < bytes.count {
            parser.feed(Data(bytes[k..<min(bytes.count, k + chunk)]))
            k += chunk
        }
        parser.finish()
        return parser.error
    }

    func testBatchReaderRejectsIllFormedUTF8() {
        for (name, seq) in Self.illFormed {
            let bytes: [UInt8] = Array("a\n".utf8) + seq + [0x0A]
            XCTAssertThrowsError(try CSV.parse(Data(bytes)), name) { e in
                XCTAssertEqual((e as? CSVError)?.kind, .invalidUTF8, name)
            }
        }
    }

    func testStreamingReaderRejectsIllFormedUTF8AtEveryChunkSize() {
        for (name, seq) in Self.illFormed {
            let bytes: [UInt8] = Array("a\n".utf8) + seq
            for chunk in 1...bytes.count {
                XCTAssertEqual(streamError(bytes, chunk: chunk)?.kind, .invalidUTF8, "\(name) chunk \(chunk)")
            }
        }
    }

    func testStreamingErrorGivesTheByteOffsetOfTheBadSequence() {
        let bytes: [UInt8] = Array("a\nbc".utf8) + [0xFF]
        for chunk in 1...bytes.count {
            let e = streamError(bytes, chunk: chunk)
            XCTAssertEqual(e?.byteOffset, 4, "chunk \(chunk)")
            XCTAssertEqual(e?.line, 2, "chunk \(chunk)")
            XCTAssertEqual(e?.column, 3, "chunk \(chunk)")
        }
    }

    private struct Cell: Decodable { let a: String }

    func testDecoderRejectsIllFormedUTF8() {
        for (name, seq) in Self.illFormed {
            let bytes: [UInt8] = Array("a\n".utf8) + seq + [0x0A]
            XCTAssertThrowsError(try CSVDecoder().decode(Cell.self, from: Data(bytes)), name) { e in
                XCTAssertEqual((e as? CSVError)?.kind, .invalidUTF8, name)
            }
        }
    }

    func testWellFormedBoundaryScalarsAreAccepted() throws {
        // U+0080, U+07FF, U+0800, U+D7FF, U+E000, U+FFFD, U+10000, U+10FFFF.
        let text = "\u{80}\u{7FF}\u{800}\u{D7FF}\u{E000}\u{FFFD}\u{10000}\u{10FFFF}"
        let bytes = Array("a\n\(text)\n".utf8)
        XCTAssertEqual(try CSV.parse(Data(bytes)), [["a"], [text]])
        for chunk in 1...bytes.count {
            XCTAssertNil(streamError(bytes, chunk: chunk), "chunk \(chunk)")
        }
    }
}
