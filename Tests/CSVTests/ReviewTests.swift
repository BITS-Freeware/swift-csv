import Foundation
import XCTest
@testable import CSV

/// Regression tests for the 0.2.0 review.
final class ReviewTests: XCTestCase {
    private let lf = Dialect(recordEnd: .lf)

    private func encode<T: Encodable>(_ values: [T], _ encoder: CSVEncoder? = nil) throws -> String {
        String(decoding: try (encoder ?? CSVEncoder(dialect: lf)).encode(values), as: UTF8.self)
    }

    private func csvError(_ body: () throws -> Void) -> CSVError? {
        do {
            try body()
            return nil
        } catch {
            return error as? CSVError
        }
    }

    // MARK: - Columns

    private struct Renamed: Codable, Equatable {
        var firstName: String
        var age: Int?
        var city: String?

        enum CodingKeys: String, CodingKey {
            case firstName = "first_name", age, city = "home_city"
        }
    }

    /// 0.1.0 named the columns after the properties, and left the ones with
    /// another coding key empty.
    func testRenamedKeysKeepTheirData() throws {
        let people = [Renamed(firstName: "alice"), Renamed(firstName: "bob", age: 41, city: "X")]
        XCTAssertEqual(try encode(people), "first_name,age,home_city\nalice,,\nbob,41,X\n")
        XCTAssertEqual(try CSVDecoder().decode(Renamed.self, from: encode(people)), people)
    }

    func testColumnsThatOnlySomeRowsWrite() throws {
        let rows = [["a": 1], ["b": 2], ["a": 3, "b": 4]]
        XCTAssertEqual(try encode(rows), "a,b\n1,\n,2\n3,4\n")
    }

    func testDictionariesDecode() throws {
        XCTAssertEqual(
            try CSVDecoder().decode([String: Int].self, from: "a,b\n1,2\n3,4\n"),
            [["a": 1, "b": 2], ["a": 3, "b": 4]])
        var lenient = Dialect()
        lenient.lenient = true
        XCTAssertEqual(
            try CSVDecoder(dialect: lenient).decode([String: Int].self, from: "a,b,a\n1,2,9\n3\n"),
            [["a": 1, "b": 2], ["a": 3]])
    }

    // MARK: - Fields

    private enum Color: String, Codable { case red, green }
    private enum Size: Int, Codable { case small = 1, large }

    private struct Meters: Codable, Equatable {
        var value: Double
        init(_ value: Double) { self.value = value }
        init(from decoder: Decoder) throws { value = try decoder.singleValueContainer().decode(Double.self) }
        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(value)
        }
    }

    private struct Item: Codable, Equatable {
        var color: Color
        var size: Size?
        var id: UUID
        var page: URL?
        var width: Meters
    }

    func testTypesCodedAsOneValue() throws {
        let id = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
        let items = [
            Item(color: .red, size: .large, id: id, page: URL(string: "https://example.com/a,b"), width: Meters(1.5)),
            Item(color: .green, size: nil, id: id, page: nil, width: Meters(-2)),
        ]
        let text = try encode(items)
        XCTAssertEqual(text, """
            color,size,id,page,width
            red,2,00000000-0000-0000-0000-00000000000A,"https://example.com/a,b",1.5
            green,,00000000-0000-0000-0000-00000000000A,,-2.0

            """)
        XCTAssertEqual(try CSVDecoder().decode(Item.self, from: text), items)
    }

    func testNumbersOutOfRangeAreErrors() {
        for text in ["1e999", "-1e999"] {
            XCTAssertEqual(csvError {
                _ = try CSVDecoder().decode([String: Double].self, from: "a\n\(text)\n")
            }?.kind, .invalidField)
        }
        XCTAssertEqual(csvError {
            _ = try CSVDecoder().decode([String: Float].self, from: "a\n1e300\n")
        }?.kind, .invalidField)
        XCTAssertEqual(try CSVDecoder().decode([String: Double].self, from: "a\n-inf\n"), [["a": -.infinity]])
    }

    /// Reading a `Float` through a `Double` rounds twice.
    func testFloatsRoundOnce() throws {
        let text = "1.00000017881393432617187499"
        XCTAssertEqual(try CSVDecoder().decode([String: Float].self, from: "a\n\(text)\n"), [["a": Float(text)!]])
    }

    // MARK: - Types that are not flat

    private struct Holder<T: Codable>: Codable { var a: T }

    private struct AsksForNested: Encodable {
        enum Key: CodingKey { case a }
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: Key.self)
            _ = container.nestedUnkeyedContainer(forKey: .a)
        }
    }

    func testNestedTypesAreRefusedEvenWhenEmpty() {
        XCTAssertEqual(csvError { _ = try encode([Holder(a: [Int]())]) }?.kind, .notFlat)
        XCTAssertEqual(csvError { _ = try encode([Holder(a: ["k": 1])]) }?.kind, .notFlat)
        XCTAssertEqual(csvError { _ = try encode([AsksForNested()]) }?.kind, .notFlat)
        XCTAssertEqual(csvError { _ = try encode([[1, 2]]) }?.kind, .notFlat)
        XCTAssertEqual(csvError { _ = try encode([1, 2]) }?.kind, .notFlat)
        XCTAssertEqual(csvError { _ = try encode([Int?.none]) }?.kind, .notFlat)
        XCTAssertEqual(csvError { _ = try CSVDecoder().decode(Holder<[Int]>.self, from: "a\n1\n") }?.kind, .notFlat)
        XCTAssertEqual(csvError { _ = try CSVDecoder().decode(Int.self, from: "a\n1\n") }?.kind, .notFlat)
    }

    private struct Wrapper: Codable, Equatable {
        var row: Renamed
        init(_ row: Renamed) { self.row = row }
        init(from decoder: Decoder) throws { row = try decoder.singleValueContainer().decode(Renamed.self) }
        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(row)
        }
    }

    func testWrappersAroundARowType() throws {
        let rows = [Wrapper(Renamed(firstName: "alice", age: 30))]
        XCTAssertEqual(try encode(rows), "first_name,age,home_city\nalice,30,\n")
        XCTAssertEqual(try CSVDecoder().decode(Wrapper.self, from: encode(rows)), rows)
    }

    // MARK: - Errors

    private struct Picky: Decodable {
        static let key = CodingUserInfoKey(rawValue: "reason")!
        init(from decoder: Decoder) throws {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath,
                debugDescription: decoder.userInfo[Self.key] as? String ?? "none"))
        }
    }

    func testErrorsOfTheRowTypeArePassedOn() {
        var decoder = CSVDecoder()
        decoder.userInfo[Picky.key] = "too picky"
        XCTAssertThrowsError(try decoder.decode(Picky.self, from: "a\n1\n")) {
            guard case DecodingError.dataCorrupted(let context) = $0 else { return XCTFail("\($0)") }
            XCTAssertEqual(context.debugDescription, "too picky")
        }
    }

    func testDecodingErrorsNameTheLineInTheInput() {
        let error = csvError {
            _ = try CSVDecoder().decode([String: Int].self, from: "\"a\nb\",c\n1,2\n\"3\",4\n5,\"x\ny\"\n")
        }
        XCTAssertEqual(error?.line, 5)
        XCTAssertEqual(error?.description, "invalidField: row at line 5: c is not a valid Int (got x\ny)")
    }

    func testInvalidDialectStopsTheEncoder() {
        let encoder = CSVEncoder(dialect: Dialect(delimiter: "\""))
        XCTAssertEqual(csvError { _ = try encoder.encode([["a": 1]]) }?.kind, .invalidDialect)
    }

    func testWarningsPrintTheirDescription() throws {
        let warning = try XCTUnwrap(CSV.parseWithWarnings("a\"b", dialect: Dialect(lenient: true)).warnings.first)
        XCTAssertEqual("\(warning)", "quoteInUnquotedField at line 1, column 2, byte offset 1")
    }

    func testInvalidUTF8HasAPosition() {
        let error = csvError { _ = try CSV.parse(Data([0x61, 0x0A, 0xC3, 0xA9, 0xFF])) }
        XCTAssertEqual(error, CSVError(kind: .invalidUTF8, line: 2, column: 2, byteOffset: 4))
    }

    // MARK: - Writer and dates

    func testALoneEmptyFieldIsNotABlankLine() throws {
        let out = CSV.write(header: ["a"], rows: [[""], ["x"]], dialect: lf)
        XCTAssertEqual(String(decoding: out, as: UTF8.self), "a\n\"\"\nx\n")
        XCTAssertEqual(try CSV.parse(out), [["a"], [""], ["x"]])
        XCTAssertEqual(CSV.write(header: ["a", "b"], rows: [["", ""]], dialect: lf), Data("a,b\n,\n".utf8))
    }

    func testSanitizerCoversLineFeedsAndFullWidthForms() {
        for text in ["\n=1", "\u{FF1D}1+1", "\u{FF0B}1", "\u{FF0D}1", "\u{FF20}A1"] {
            XCTAssertEqual(CSVEncoder.sanitized(text), "'" + text)
        }
    }

    func testDatesRoundTripWithEveryStrategy() throws {
        let rows = [["d": Date(timeIntervalSince1970: 1_700_000_000)], ["d": Date(timeIntervalSince1970: -86_400)]]
        let strategies: [(CSVEncoder.DateStrategy, CSVDecoder.DateStrategy)] = [
            (.iso8601, .iso8601), (.iso8601WithFractionalSeconds, .iso8601WithFractionalSeconds),
            (.formatted("yyyy-MM-dd HH:mm:ss Z"), .formatted("yyyy-MM-dd HH:mm:ss Z")),
            (.unixTimestamp, .unixTimestamp), (.secondsSince1970, .secondsSince1970),
        ]
        for (out, back) in strategies {
            let text = try encode(rows, CSVEncoder(date: out))
            XCTAssertEqual(try CSVDecoder(date: back).decode([String: Date].self, from: text), rows, "\(out)")
        }
    }

    // MARK: - The reader

    /// A row used to wait for the byte after its line feed.
    func testRowsAreDeliveredAtTheirLineFeed() {
        var rows: [[String]] = []
        let parser = CSVStreamParser { rows.append($0) }
        parser.feed(Data("a,b\r\n".utf8))
        XCTAssertEqual(rows, [["a", "b"]])
        parser.feed(Data("c,\"d\"\n".utf8))
        XCTAssertEqual(rows.count, 2)
        parser.feed(Data("e,f\r".utf8))
        XCTAssertEqual(rows.count, 2, "a CR may be half of a CRLF")
    }

    /// The callback may look at the parser that calls it.
    func testCallbackMayReadTheParser() {
        var seen = 0
        var parser: CSVStreamParser?
        parser = CSVStreamParser(dialect: Dialect(lenient: true)) { _ in seen += parser?.warnings.count ?? 0 }
        parser?.feed(Data("a\"b\nc\n".utf8))
        parser?.finish()
        parser = nil
        XCTAssertEqual(seen, 2)
    }

    func testManyWarningsOnOneLineStayLinear() throws {
        let text = String(repeating: "\"é", count: 100_000)
        let result = try CSV.parseWithWarnings("x" + text, dialect: Dialect(lenient: true))
        XCTAssertEqual(result.warnings.count, 100_000)
        XCTAssertEqual(result.warnings.last?.column, 200_000)
    }

    func testCRDialectAcceptsCRAfterStrayText() throws {
        let dialect = Dialect(recordEnd: .cr, lenient: true)
        let result = try CSV.parseWithWarnings("\"a\"b\rc\r", dialect: dialect)
        XCTAssertEqual(result.rows, [["ab"], ["c"]])
        XCTAssertEqual(result.warnings.map(\.kind), [.textAfterClosingQuote])
    }
}
