import Foundation
import XCTest
@testable import CSV

/// M3: header handling, `CSV.Row` lookup, and row field-count checks.
final class HeaderTests: XCTestCase {
    private let lf = Dialect(recordEnd: .lf)

    // MARK: - Header modes

    func testFirstRowHeaderIsDefault() throws {
        let table = try CSV.parseTable("a,b\n1,2\n3,4", dialect: lf)
        XCTAssertEqual(table.header, ["a", "b"])
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(table.rows[0].fields, ["1", "2"])
        XCTAssertEqual(table.rows[1].fields, ["3", "4"])
    }

    func testFirstRowHeaderExplicit() throws {
        let table = try CSV.parseTable("a,b\n1,2", header: .firstRow, dialect: lf)
        XCTAssertEqual(table.header, ["a", "b"])
        XCTAssertEqual(table.rows.count, 1)
    }

    func testSuppliedHeaderTreatsEveryRowAsData() throws {
        let table = try CSV.parseTable("a,b\n1,2", header: .supplied(["x", "y"]), dialect: lf)
        XCTAssertEqual(table.header, ["x", "y"])
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(table.rows[0].fields, ["a", "b"])
        XCTAssertEqual(table.rows[1].fields, ["1", "2"])
    }

    func testNoHeaderHasEmptyHeaderAndAllRowsAreData() throws {
        let table = try CSV.parseTable("a,b\n1,2", header: .none, dialect: lf)
        XCTAssertEqual(table.header, [])
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(table.rows[0].fields, ["a", "b"])
    }

    func testEmptyInputHasNoHeaderAndNoRows() throws {
        let table = try CSV.parseTable("", dialect: lf)
        XCTAssertEqual(table.header, [])
        XCTAssertEqual(table.rows.count, 0)
    }

    func testHeaderOnlyInputHasHeaderAndNoRows() throws {
        let table = try CSV.parseTable("a,b", dialect: lf)
        XCTAssertEqual(table.header, ["a", "b"])
        XCTAssertEqual(table.rows.count, 0)
    }

    // MARK: - Row lookup

    func testRowLookupByIndex() throws {
        let table = try CSV.parseTable("a,b\n1,2", dialect: lf)
        let row = table.rows[0]
        XCTAssertEqual(row[0], "1")
        XCTAssertEqual(row[1], "2")
        XCTAssertNil(row[2])
        XCTAssertNil(row[-1])
    }

    func testRowLookupByName() throws {
        let table = try CSV.parseTable("a,b\n1,2", dialect: lf)
        let row = table.rows[0]
        XCTAssertEqual(row.field(named: "a"), "1")
        XCTAssertEqual(row.field(named: "b"), "2")
        XCTAssertNil(row.field(named: "c"))
    }

    func testRowLookupByNameWithNoHeaderIsNil() throws {
        let table = try CSV.parseTable("a,b", header: .none, dialect: lf)
        XCTAssertNil(table.rows[0].field(named: "a"))
        XCTAssertEqual(table.rows[0][0], "a")
    }

    // MARK: - Duplicate and empty header names

    func testDuplicateHeaderNameIsAnErrorInStrictMode() {
        XCTAssertThrowsError(try CSV.parseTable("a,a\n1,2", dialect: lf)) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .duplicateHeaderName)
        }
    }

    func testDuplicateHeaderNameIsAWarningInLenientMode() throws {
        let table = try CSV.parseTable("a,a\n1,2", dialect: Dialect(recordEnd: .lf, lenient: true))
        XCTAssertEqual(table.header, ["a", "a"])
        XCTAssertEqual(table.rows[0].field(named: "a"), "1")
        XCTAssertTrue(table.warnings.contains { $0.kind == .duplicateHeaderName })
    }

    func testEmptyHeaderNameIsAnErrorInStrictMode() {
        XCTAssertThrowsError(try CSV.parseTable("a,,b\n1,2,3", dialect: lf)) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .emptyHeaderName)
        }
    }

    func testEmptyHeaderNameIsAWarningInLenientMode() throws {
        let table = try CSV.parseTable("a,,b\n1,2,3", dialect: Dialect(recordEnd: .lf, lenient: true))
        XCTAssertEqual(table.header, ["a", "", "b"])
        XCTAssertTrue(table.warnings.contains { $0.kind == .emptyHeaderName })
    }

    func testSuppliedDuplicateHeaderNameIsAnErrorInStrictMode() {
        XCTAssertThrowsError(try CSV.parseTable("1,2", header: .supplied(["a", "a"]), dialect: lf)) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .duplicateHeaderName)
        }
    }

    func testSuppliedEmptyHeaderNameIsAWarningInLenientMode() throws {
        let table = try CSV.parseTable("1,2", header: .supplied(["a", ""]), dialect: Dialect(recordEnd: .lf, lenient: true))
        XCTAssertEqual(table.header, ["a", ""])
        XCTAssertTrue(table.warnings.contains { $0.kind == .emptyHeaderName })
    }

    // MARK: - Row field-count checks

    func testShortRowIsAnErrorInStrictMode() {
        XCTAssertThrowsError(try CSV.parseTable("a,b\n1", dialect: lf)) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .raggedRow)
        }
    }

    func testLongRowIsAnErrorInStrictMode() {
        XCTAssertThrowsError(try CSV.parseTable("a,b\n1,2,3", dialect: lf)) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .raggedRow)
        }
    }

    func testShortRowIsAWarningInLenientMode() throws {
        let table = try CSV.parseTable("a,b\n1", dialect: Dialect(recordEnd: .lf, lenient: true))
        XCTAssertEqual(table.rows[0].fields, ["1"])
        XCTAssertTrue(table.warnings.contains { $0.kind == .raggedRow })
    }

    func testLongRowIsAWarningInLenientMode() throws {
        let table = try CSV.parseTable("a,b\n1,2,3", dialect: Dialect(recordEnd: .lf, lenient: true))
        XCTAssertEqual(table.rows[0].fields, ["1", "2", "3"])
        XCTAssertTrue(table.warnings.contains { $0.kind == .raggedRow })
    }

    func testSuppliedHeaderWidthMismatchIsAnErrorInStrictMode() {
        XCTAssertThrowsError(try CSV.parseTable("1,2", header: .supplied(["a"]), dialect: lf)) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .raggedRow)
        }
    }

    func testSuppliedHeaderWidthMismatchIsAWarningInLenientMode() throws {
        let table = try CSV.parseTable("1,2", header: .supplied(["a"]), dialect: Dialect(recordEnd: .lf, lenient: true))
        XCTAssertEqual(table.header, ["a"])
        XCTAssertTrue(table.warnings.contains { $0.kind == .raggedRow })
    }

    // MARK: - Warnings from the parser carry through

    func testParserWarningsCarryThroughToTable() throws {
        let table = try CSV.parseTable("a,b\n\"1\"x,2", dialect: Dialect(recordEnd: .lf, lenient: true))
        XCTAssertTrue(table.warnings.contains { $0.kind == .textAfterClosingQuote })
    }
}
