import XCTest
@testable import CSV

/// Guards the examples in README.md: each one compiles and behaves exactly
/// as documented, so the README cannot drift from the real API.
final class READMEExampleTests: XCTestCase {
    func testParseSimple() throws {
        let rows = try CSV.parse("name,age\nalice,30\nbob,41\n")
        XCTAssertEqual(rows, [["name", "age"], ["alice", "30"], ["bob", "41"]])
    }

    func testParseQuoted() throws {
        let rows = try CSV.parse("\"Smith, John\",\"line1\nline2\",\n")
        XCTAssertEqual(rows, [["Smith, John", "line1\nline2", ""]])
    }

    func testParseErrorCarriesLocation() {
        do {
            _ = try CSV.parse("a,b\nx\"y,z\n")
            XCTFail("expected an error")
        } catch let error as CSVError {
            XCTAssertEqual(error.kind, .quoteInUnquotedField)
            XCTAssertEqual(error.line, 2)
            XCTAssertEqual(error.column, 2)
            XCTAssertEqual(error.byteOffset, 5)
        } catch {
            XCTFail("wrong error type: \(error)")
        }
    }

    func testParseWithWarningsLenient() throws {
        let result = try CSV.parseWithWarnings("a,b\n1\n", dialect: Dialect(lenient: true))
        XCTAssertEqual(result.rows, [["a", "b"], ["1"]])
        XCTAssertFalse(result.warnings.isEmpty)
    }

    func testDialectOptions() throws {
        var dialect = Dialect()
        dialect.delimiter = ";"
        dialect.recordEnd = .lf
        dialect.bom = .strip
        dialect.trim = true
        dialect.lenient = true
        let rows = try CSV.parse("a;b\n1;2\n", dialect: dialect)
        XCTAssertEqual(rows, [["a", "b"], ["1", "2"]])
    }

    func testParseTableHeaderModes() throws {
        let text = "name,age\nalice,30\n"
        let t1 = try CSV.parseTable(text)
        XCTAssertEqual(t1.header, ["name", "age"])
        XCTAssertEqual(t1.rows.count, 1)

        let t2 = try CSV.parseTable("alice,30\n", header: .supplied(["name", "age"]))
        XCTAssertEqual(t2.header, ["name", "age"])
        XCTAssertEqual(t2.rows.count, 1)

        let t3 = try CSV.parseTable("alice,30\n", header: .none)
        XCTAssertEqual(t3.header, [])
        XCTAssertEqual(t3.rows.count, 1)
    }

    func testRowLookup() throws {
        let table = try CSV.parseTable("name,age\nalice,30\n")
        let row = table.rows[0]
        XCTAssertEqual(row[0], "alice")
        XCTAssertEqual(row.field(named: "age"), "30")
    }

    func testWrite() throws {
        let data = CSV.write(
            header: ["name", "age"],
            rows: [["alice", "30"], ["bob", "41"]],
            dialect: Dialect()
        )
        let rows = try CSV.parse(data)
        XCTAssertEqual(rows, [["name", "age"], ["alice", "30"], ["bob", "41"]])
    }

    func testStreamParserManual() throws {
        let text = "a,b\n1,2\n3,4\n"
        var rows: [[String]] = []
        var parser = CSVStreamParser(dialect: Dialect()) { row in rows.append(row) }
        let bytes = Array(text.utf8)
        // Feed in two chunks, splitting mid-row.
        parser.feed(Data(bytes.prefix(5)))
        XCTAssertNil(parser.error)
        parser.feed(Data(bytes[5...]))
        parser.finish()
        if let error = parser.error { throw error }
        XCTAssertEqual(rows, [["a", "b"], ["1", "2"], ["3", "4"]])
    }

    struct Person: Codable, Equatable {
        let name: String
        let age: Int
        let email: String?
    }

    func testCodableRoundTrip() throws {
        let people = [Person(name: "alice", age: 30, email: nil),
                      Person(name: "bob", age: 41, email: "bob@example.com")]
        let encoder = CSVEncoder()
        let bytes = try encoder.encode(people)
        let decoder = CSVDecoder()
        let decoded = try decoder.decode(Person.self, from: bytes)
        XCTAssertEqual(decoded, people)
    }

    func testCodableStrategies() throws {
        let decoder = CSVDecoder(
            bool: CSVDecoder.BoolStrategy(trueString: "Y", falseString: "N"),
            date: .iso8601
        )
        struct Rec: Codable, Equatable {
            let flag: Bool
            let when: Date
        }
        let data = "flag,when\nY,2026-12-02T17:30:00Z\n"
        let recs = try decoder.decode(Rec.self, from: data)
        XCTAssertEqual(recs.count, 1)
        XCTAssertEqual(recs[0].flag, true)
    }
}
