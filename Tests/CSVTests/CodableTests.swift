import Foundation
import XCTest
@testable import CSV

/// M6: `CSVDecoder` and `CSVEncoder` for flat `Codable` types.
///
/// Covers each supported scalar type, optionals as empty fields, the
/// configurable `Bool` and `Date` strategies, every error, and the
/// decode-then-encode round trip of a suite file in strict mode.
final class CodableTests: XCTestCase {

    // MARK: - Fixtures

    struct Person: Codable, Equatable {
        var name: String
        var age: Int
        var score: Double
        var active: Bool
        var balance: Decimal
        var born: Date
    }

    struct OptionalRow: Codable, Equatable {
        var a: Int
        var b: Int?
    }

    struct Inner: Codable { var x: Int }
    struct Nested: Codable { var a: Int; var inner: Inner }

    private let lf = Dialect(recordEnd: .lf)

    /// Asserts that `body` throws a `CSVError` with exactly `kind`.
    private func assertCSVErrorKind(_ kind: CSVError.Kind, _ body: () throws -> Void) {
        XCTAssertThrowsError(try body()) { error in
            guard let csvError = error as? CSVError, csvError.kind == kind else {
                return XCTFail("expected CSVError kind \(kind), got \(error)")
            }
        }
    }

    // MARK: - Decoder: each supported type

    func testDecodeEachSupportedType() throws {
        let born = Date(timeIntervalSince1970: 0)
        let bornISO = ISO8601DateFormatter().string(from: born)
        let csv = "name,age,score,active,balance,born\n"
            + "alice,30,9.5,true,100.25,\(bornISO)\n"
        let values = try CSVDecoder().decode(Person.self, from: csv)
        XCTAssertEqual(values.count, 1)
        XCTAssertEqual(values[0].name, "alice")
        XCTAssertEqual(values[0].age, 30)
        XCTAssertEqual(values[0].score, 9.5)
        XCTAssertEqual(values[0].active, true)
        XCTAssertEqual(values[0].balance, Decimal(string: "100.25")!)
        XCTAssertEqual(values[0].born, born)
    }

    func testDecodeMultipleRows() throws {
        let csv = "a,b\n1,2\n3,4\n"
        let values = try CSVDecoder().decode(OptionalRow.self, from: csv)
        XCTAssertEqual(values.count, 2)
        XCTAssertEqual(values[0].a, 1)
        XCTAssertEqual(values[1].a, 3)
    }

    // MARK: - Decoder: optionals as empty fields

    func testDecodeOptionalEmptyFieldIsNil() throws {
        let csv = "a,b\n1,\n"
        let values = try CSVDecoder().decode(OptionalRow.self, from: csv)
        XCTAssertEqual(values[0].a, 1)
        XCTAssertNil(values[0].b)
    }

    func testDecodeOptionalPresentField() throws {
        let csv = "a,b\n1,7\n"
        let values = try CSVDecoder().decode(OptionalRow.self, from: csv)
        XCTAssertEqual(values[0].a, 1)
        XCTAssertEqual(values[0].b, 7)
    }

    // MARK: - Decoder: Bool spellings

    func testDecodeBoolDefaultSpellings() throws {
        let csv = "flag\ntrue\nfalse\n"
        let values = try CSVDecoder().decode(BoolRow.self, from: csv)
        XCTAssertEqual(values[0].flag, true)
        XCTAssertEqual(values[1].flag, false)
    }

    func testDecodeBoolCustomSpellings() throws {
        let csv = "flag\nyes\nno\n"
        let decoder = CSVDecoder(bool: .init(trueString: "yes", falseString: "no"))
        let values = try decoder.decode(BoolRow.self, from: csv)
        XCTAssertEqual(values[0].flag, true)
        XCTAssertEqual(values[1].flag, false)
    }

    // MARK: - Decoder: Date strategies

    func testDecodeDateISO8601() throws {
        let csv = "when\n2026-12-02T17:30:00Z\n"
        let values = try CSVDecoder().decode(DateRow.self, from: csv)
        XCTAssertEqual(values[0].when, ISO8601DateFormatter().date(from: "2026-12-02T17:30:00Z")!)
    }

    func testDecodeDateFormatted() throws {
        let csv = "when\n2026-12-02\n"
        let decoder = CSVDecoder(date: .formatted("yyyy-MM-dd"))
        let values = try decoder.decode(DateRow.self, from: csv)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        XCTAssertEqual(values[0].when, f.date(from: "2026-12-02")!)
    }

    func testDecodeDateUnixTimestamp() throws {
        let csv = "when\n1000\n"
        let decoder = CSVDecoder(date: .unixTimestamp)
        let values = try decoder.decode(DateRow.self, from: csv)
        // `.unixTimestamp` keeps 0.1.0's 2001 reference date.
        XCTAssertEqual(values[0].when, Date(timeIntervalSinceReferenceDate: 1000))
    }

    func testDecodeDateSecondsSince1970() throws {
        let decoder = CSVDecoder(date: .secondsSince1970)
        let values = try decoder.decode(DateRow.self, from: "when\n1000\n")
        XCTAssertEqual(values[0].when, Date(timeIntervalSince1970: 1000))
    }

    // MARK: - Decoder: errors

    func testDecodeMissingColumnThrows() {
        // `b` and `c` are required in SimpleRow but absent from the header.
        assertCSVErrorKind(.missingColumn) {
            _ = try CSVDecoder().decode(SimpleRow.self, from: "a\n1\n")
        }
    }

    func testDecodeBadBoolThrows() {
        assertCSVErrorKind(.invalidField) {
            _ = try CSVDecoder().decode(BoolRow.self, from: "flag\nmaybe\n")
        }
    }

    func testDecodeBadIntThrows() {
        assertCSVErrorKind(.invalidField) {
            _ = try CSVDecoder().decode(IntRow.self, from: "n\nnotanint\n")
        }
    }

    func testDecodeBadDoubleThrows() {
        assertCSVErrorKind(.invalidField) {
            _ = try CSVDecoder().decode(DoubleRow.self, from: "score\nnotanumber\n")
        }
    }

    func testDecodeBadDecimalThrows() {
        assertCSVErrorKind(.invalidField) {
            _ = try CSVDecoder().decode(DecimalRow.self, from: "balance\nnotanumber\n")
        }
    }

    func testDecodeBadDateThrows() {
        assertCSVErrorKind(.invalidField) {
            _ = try CSVDecoder().decode(DateRow.self, from: "when\nnotadate\n")
        }
    }

    func testDecodeNestedTypeThrows() {
        assertCSVErrorKind(.notFlat) {
            _ = try CSVDecoder().decode(Nested.self, from: "a,inner\n1,2\n")
        }
    }

    // MARK: - Encoder: header, nil, spellings

    func testEncodeHeaderFromCodingKeys() throws {
        let data = try CSVEncoder(dialect: lf).encode([OptionalRow(a: 1, b: 2)])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a,b\n1,2\n")
    }

    func testEncodeNilOptionalIsEmptyField() throws {
        let data = try CSVEncoder(dialect: lf).encode([OptionalRow(a: 1, b: nil)])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "a,b\n1,\n")
    }

    func testEncodeBoolCustomSpellings() throws {
        let encoder = CSVEncoder(dialect: lf, bool: .init(trueString: "yes", falseString: "no"))
        let data = try encoder.encode([BoolRow(flag: true), BoolRow(flag: false)])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "flag\nyes\nno\n")
    }

    func testEncodeDateUnixTimestamp() throws {
        let encoder = CSVEncoder(dialect: lf, date: .unixTimestamp)
        let data = try encoder.encode([DateRow(when: Date(timeIntervalSinceReferenceDate: 1000))])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "when\n1000\n")
    }

    func testEncodeDateSecondsSince1970() throws {
        let encoder = CSVEncoder(dialect: lf, date: .secondsSince1970)
        let data = try encoder.encode([DateRow(when: Date(timeIntervalSince1970: 1000))])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "when\n1000\n")
    }

    func testEncodeEmptyArrayIsEmpty() throws {
        let data = try CSVEncoder().encode([OptionalRow]())
        XCTAssertEqual(data.count, 0)
    }

    func testEncodeNestedTypeThrows() {
        assertCSVErrorKind(.notFlat) {
            _ = try CSVEncoder(dialect: lf).encode([Nested(a: 1, inner: Inner(x: 2))])
        }
    }

    // MARK: - Round trip: decode then encode a suite file, same bytes

    func testRoundTripSuiteFileSameBytesStrict() throws {
        // simple.csv is "a,b,c\n1,2,3\n" (LF record ends, no trailing blank).
        let suite = try SpectrumHarness.loadAll()
        guard let simple = suite.first(where: { $0.name == "simple.csv" }) else {
            throw SpectrumHarness.SuiteError(message: "simple.csv not in suite")
        }
        // The file uses LF record ends, so round-trip with an LF dialect.
        let decoder = CSVDecoder(dialect: lf)
        let encoder = CSVEncoder(dialect: lf)
        let values = try decoder.decode(SimpleRow.self, from: simple.csvData)
        XCTAssertEqual(values.count, 1)
        let out = try encoder.encode(values)
        XCTAssertEqual(out, simple.csvData, "round trip changed the bytes")
    }
}

// MARK: - Small row types used by the tests

struct BoolRow: Codable, Equatable { var flag: Bool }
struct DateRow: Codable, Equatable { var when: Date }
struct DoubleRow: Codable, Equatable { var score: Double }
struct DecimalRow: Codable, Equatable { var balance: Decimal }
struct IntRow: Codable, Equatable { var n: Int }
struct SimpleRow: Codable, Equatable { var a: Int; var b: Int; var c: Int }
