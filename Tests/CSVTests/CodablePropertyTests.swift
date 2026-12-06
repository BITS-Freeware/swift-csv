import Foundation
import XCTest
@testable import CSV

/// Seeded round trips through `CSVEncoder` and `CSVDecoder`.
final class CodablePropertyTests: XCTestCase {
    private struct Record: Codable, Equatable {
        var text: String
        var note: String?
        var flag: Bool
        var i8: Int8, i16: Int16, i32: Int32, i64: Int64, int: Int
        var u8: UInt8, u16: UInt16, u32: UInt32, u64: UInt64, uint: UInt
        var double: Double
        var float: Float
        var decimal: Decimal
        var when: Date
        var maybe: Int?
    }

    private func randomRecord(_ rng: inout SplitMix64) -> Record {
        var double = Double(bitPattern: rng.next())
        if double.isNaN { double = .infinity }
        var float = Float(bitPattern: UInt32(truncatingIfNeeded: rng.next()))
        if float.isNaN { float = -.infinity }
        // A non-nil empty optional string reads back as nil, so skip it.
        let note: String? = rng.chance(30) ? nil : "n" + Drive.randomField(&rng)
        let digits = String(rng.next() % 1_000_000_000)
        return Record(
            text: Drive.randomField(&rng), note: note, flag: rng.chance(50),
            i8: .init(truncatingIfNeeded: rng.next()), i16: .init(truncatingIfNeeded: rng.next()),
            i32: .init(truncatingIfNeeded: rng.next()), i64: .init(truncatingIfNeeded: rng.next()),
            int: .init(truncatingIfNeeded: rng.next()),
            u8: .init(truncatingIfNeeded: rng.next()), u16: .init(truncatingIfNeeded: rng.next()),
            u32: .init(truncatingIfNeeded: rng.next()), u64: rng.next(), uint: .init(truncatingIfNeeded: rng.next()),
            double: double, float: float,
            decimal: Decimal(string: (rng.chance(50) ? "-" : "") + digits + "." + digits)!,
            when: Date(timeIntervalSince1970: TimeInterval(Int64(truncatingIfNeeded: rng.next()) % 10_000_000_000)),
            maybe: rng.chance(50) ? nil : Int(truncatingIfNeeded: rng.next())
        )
    }

    func testEncodeThenDecodeRoundTrips() throws {
        var rng = SplitMix64(seed: 0xC5F_0004)
        for n in 0..<40 {
            var dialect = Drive.randomDialect(&rng)
            dialect.lenient = false
            let records = (0..<(1 + rng.below(8))).map { _ in randomRecord(&rng) }
            let data = try CSVEncoder(dialect: dialect, date: .unixTimestamp).encode(records)
            let back = try CSVDecoder(dialect: dialect, date: .unixTimestamp).decode(Record.self, from: data)
            XCTAssertEqual(back, records, "case \(n)")
        }
    }
}
