import Foundation
import XCTest
@testable import CSV

/// Untrusted input must make the Codable layer throw, never trap.
final class CodableHostileInputTests: XCTestCase {
    private struct Narrow: Codable {
        let i8: Int8?, i16: Int16?, i32: Int32?, u8: UInt8?, u16: UInt16?, u32: UInt32?
    }

    private func assertInvalid(_ csv: String, _ dialect: Dialect = Dialect(), file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try CSVDecoder(dialect: dialect).decode(Narrow.self, from: csv), file: file, line: line) { e in
            XCTAssertEqual((e as? CSVError)?.kind, .invalidField, csv, file: file, line: line)
        }
    }

    func testOutOfRangeNarrowIntegersThrow() {
        let h = "i8,i16,i32,u8,u16,u32\r\n"
        assertInvalid(h + "128,,,,,\r\n")
        assertInvalid(h + "-129,,,,,\r\n")
        assertInvalid(h + ",32768,,,,\r\n")
        assertInvalid(h + ",,2147483648,,,\r\n")
        assertInvalid(h + ",,,256,,\r\n")
        assertInvalid(h + ",,,,65536,\r\n")
        assertInvalid(h + ",,,,,4294967296\r\n")
    }

    func testNarrowIntegerLimitsDecode() throws {
        let h = "i8,i16,i32,u8,u16,u32\r\n"
        let v = try CSVDecoder().decode(Narrow.self, from: h + "-128,-32768,-2147483648,255,65535,4294967295\r\n")
        XCTAssertEqual(v[0].i8, .min)
        XCTAssertEqual(v[0].i16, .min)
        XCTAssertEqual(v[0].i32, .min)
        XCTAssertEqual(v[0].u8, .max)
        XCTAssertEqual(v[0].u16, .max)
        XCTAssertEqual(v[0].u32, .max)
    }

    private struct AB: Codable, Equatable { let a: String; let b: String? }
    private struct ABC: Codable { let a: String; let c: String }

    func testShortLenientRowDecodesMissingOptionalAsNil() throws {
        var d = Dialect()
        d.lenient = true
        let v = try CSVDecoder(dialect: d).decode(AB.self, from: "a,b\r\n1\r\n")
        XCTAssertEqual(v, [AB(a: "1", b: nil)])
    }

    func testShortLenientRowMissingRequiredFieldThrows() {
        var d = Dialect()
        d.lenient = true
        XCTAssertThrowsError(try CSVDecoder(dialect: d).decode(ABC.self, from: "a,b,c\r\n1\r\n")) { e in
            XCTAssertEqual((e as? CSVError)?.kind, .raggedRow)
        }
    }

    private struct Dec: Codable { let x: Decimal }

    func testDecimalMustBeAWholeNumberLiteral() {
        for bad in ["12abc", " 1", "1 ", "1.2.3", "", "+", "1e", "0x10", "\u{0663}"] {
            XCTAssertThrowsError(try CSVDecoder().decode(Dec.self, from: "x\r\n\"\(bad)\"\r\n"), bad) { e in
                XCTAssertEqual((e as? CSVError)?.kind, .invalidField, bad)
            }
        }
    }

    func testDecimalLiteralsDecode() throws {
        for (text, want) in [("-1.5", Decimal(string: "-1.5")!), ("+2", 2), ("1e3", 1000), (".5", Decimal(string: "0.5")!), ("7.", 7)] {
            XCTAssertEqual(try CSVDecoder().decode(Dec.self, from: "x\r\n\(text)\r\n")[0].x, want, text)
        }
    }

    private struct When: Codable { let when: Date }

    func testUnrepresentableUnixTimestampThrowsInsteadOfTrapping() {
        for strategy in [CSVEncoder.DateStrategy.unixTimestamp, .secondsSince1970] {
            let enc = CSVEncoder(date: strategy)
            for t in [1e300, -1e300, Double.nan, Double.infinity] {
                XCTAssertThrowsError(try enc.encode([When(when: Date(timeIntervalSince1970: t))]), "\(t)") { e in
                    XCTAssertEqual((e as? CSVError)?.kind, .invalidField)
                }
            }
        }
    }
}
