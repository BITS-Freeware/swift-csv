import Foundation
import XCTest
@testable import CSV

/// Seeded property tests: random tables round-trip through the writer and
/// both readers, in every dialect the generator can pick.
final class PropertyTests: XCTestCase {
    private func randomRows(_ rng: inout SplitMix64) -> [[String]] {
        let width = 1 + rng.below(4)
        return (0..<(1 + rng.below(5))).map { _ in (0..<width).map { _ in Drive.randomField(&rng) } }
    }

    func testWriteThenReadRoundTripsAndRewriteIsStable() throws {
        var rng = SplitMix64(seed: 0xC5F_0001)
        for n in 0..<1_500 {
            let dialect = Drive.randomDialect(&rng)
            let rows = randomRows(&rng)
            let alwaysQuote = rng.chance(20)
            let data = CSV.write(header: [], rows: rows, dialect: dialect, alwaysQuote: alwaysQuote)
            let result = try CSV.parseWithWarnings(data, dialect: dialect)
            XCTAssertEqual(result.rows, rows, "case \(n): \(dialect)")
            XCTAssertEqual(result.warnings, [], "case \(n): writer output needs no repair")
            // serialize(parse(s)) == s
            let again = CSV.write(header: [], rows: result.rows, dialect: dialect, alwaysQuote: alwaysQuote)
            XCTAssertEqual(again, data, "case \(n)")
            // The streaming reader agrees at random chunk sizes.
            var chunkRng = SplitMix64(seed: UInt64(n))
            let streamed = Drive.stream(Array(data), dialect) { _ in 1 + chunkRng.below(7) }
            XCTAssertNil(streamed.error, "case \(n)")
            XCTAssertEqual(streamed.rows, rows, "case \(n)")
        }
    }

    func testStreamingMatchesBatchAtEveryTwoWaySplit() {
        var rng = SplitMix64(seed: 0xC5F_0002)
        for n in 0..<120 {
            let dialect = Drive.randomDialect(&rng)
            // Writer output and raw token soup (often malformed CSV).
            let bytes: [UInt8]
            if rng.chance(50) {
                bytes = Array(CSV.write(header: [], rows: randomRows(&rng), dialect: dialect))
            } else {
                bytes = Array((0..<rng.below(12)).map { _ in Drive.randomField(&rng) }.joined().utf8)
            }
            for split in 0...bytes.count {
                if let m = Drive.mismatch(bytes, dialect, sizes: { $0 == 0 && split > 0 ? split : bytes.count }) {
                    XCTFail("case \(n) split \(split): \(m)")
                    return
                }
            }
            if let m = Drive.mismatch(bytes, dialect, sizes: { _ in 1 }) {
                XCTFail("case \(n) 1-byte chunks: \(m)")
            }
        }
    }

    func testStrictParseInvariants() {
        var rng = SplitMix64(seed: 0xC5F_0003)
        for _ in 0..<600 {
            var dialect = Drive.randomDialect(&rng)
            dialect.lenient = false
            let text = (0..<rng.below(10)).map { _ in Drive.randomField(&rng) }.joined()
            guard let result = try? CSV.parseWithWarnings(text, dialect: dialect) else { continue }
            // Strict mode warns only about a BOM, and only when asked to.
            XCTAssertTrue(result.warnings.allSatisfy { $0.kind == .byteOrderMark && dialect.bom == .stripWithWarning })
            if let w = result.rows.first?.count {
                XCTAssertTrue(result.rows.allSatisfy { $0.count == w }, "ragged strict result for \(text.debugDescription)")
            }
        }
    }
}
