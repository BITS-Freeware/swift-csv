import XCTest
@testable import CSV

/// One passing and one failing test for each RFC 4180 section 2 rule that
/// has a failure mode; passing tests for the rules that only constrain
/// what is allowed.
final class RFC4180RuleTests: XCTestCase {
    private func parse(_ s: String) throws -> [[String]] { try CSV.parse(s) }

    // MARK: - Fields are separated by commas

    func testFieldsAreSeparatedByCommas() throws {
        XCTAssertEqual(try parse("a,b,c"), [["a", "b", "c"]])
    }

    // MARK: - Each field contains zero or more characters

    func testEmptyFields() throws {
        XCTAssertEqual(try parse("a,,c"), [["a", "", "c"]])
        XCTAssertEqual(try parse(",,,"), [["", "", "", ""]])
    }

    // MARK: - The last record may or may not have an ending line break

    func testTrailingLineBreakIsOptional() throws {
        XCTAssertEqual(try parse("a,b\n"), [["a", "b"]])
        XCTAssertEqual(try parse("a,b"), [["a", "b"]])
        XCTAssertEqual(try parse("a,b\r\n"), [["a", "b"]])
    }

    // MARK: - Each record is on a separate line, delimited by a line break

    func testCRLFAndLFRecordEnds() throws {
        XCTAssertEqual(try parse("a,b\r\nc,d"), [["a", "b"], ["c", "d"]])
        XCTAssertEqual(try parse("a,b\nc,d"), [["a", "b"], ["c", "d"]])
    }

    func testBareCarriageReturnIsAnError() {
        do {
            _ = try parse("a,b\rc,d")
            XCTFail("expected bareCarriageReturn")
        } catch let e as CSVError where e.kind == .bareCarriageReturn {
            XCTAssertEqual(e.line, 1)
            XCTAssertEqual(e.column, 4)
            XCTAssertEqual(e.byteOffset, 3)
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    func testBareCarriageReturnInsideQuotedFieldIsAnError() {
        do {
            _ = try parse("\"a\rb\",c")
            XCTFail("expected bareCarriageReturn")
        } catch let e as CSVError where e.kind == .bareCarriageReturn {
            XCTAssertEqual(e.line, 1)
            XCTAssertEqual(e.byteOffset, 2)
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    // MARK: - The last field may be followed by an optional ending comma

    func testTrailingCommaIsAllowed() throws {
        XCTAssertEqual(try parse("a,b,"), [["a", "b", ""]])
    }

    // MARK: - Fields may be surrounded by spacing; space is part of the field

    func testSpacesArePartOfTheField() throws {
        XCTAssertEqual(try parse(" a , b "), [[" a ", " b "]])
    }

    // MARK: - A field may contain embedded commas, quotes and line breaks

    func testQuotedFieldMayContainCommas() throws {
        XCTAssertEqual(try parse("\"a,b\",c"), [["a,b", "c"]])
    }

    func testQuotedFieldMayContainLineBreaks() throws {
        XCTAssertEqual(try parse("\"a\nb\",c"), [["a\nb", "c"]])
        XCTAssertEqual(try parse("\"a\r\nb\",c"), [["a\r\nb", "c"]])
    }

    // MARK: - A double quote is escaped by preceding it with another

    func testEscapedQuote() throws {
        XCTAssertEqual(try parse("\"a\"\"b\""), [["a\"b"]])
        XCTAssertEqual(try parse("\"\"\"\""), [["\""]])
    }

    // MARK: - A field containing a quote must be quoted

    func testQuoteInUnquotedFieldIsAnError() {
        do {
            _ = try parse("a\"b,c")
            XCTFail("expected quoteInUnquotedField")
        } catch let e as CSVError where e.kind == .quoteInUnquotedField {
            XCTAssertEqual(e.line, 1)
            XCTAssertEqual(e.column, 2)
            XCTAssertEqual(e.byteOffset, 1)
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    // MARK: - A quoted field must be closed

    func testUnclosedQuoteIsAnError() {
        do {
            _ = try parse("\"abc")
            XCTFail("expected unclosedQuote")
        } catch let e as CSVError where e.kind == .unclosedQuote {
            XCTAssertEqual(e.line, 1)
            XCTAssertEqual(e.byteOffset, 4)
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    // MARK: - Nothing may follow a closing quote except a comma or line break

    func testTextAfterClosingQuoteIsAnError() {
        do {
            _ = try parse("\"a\"x")
            XCTFail("expected textAfterClosingQuote")
        } catch let e as CSVError where e.kind == .textAfterClosingQuote {
            XCTAssertEqual(e.line, 1)
            XCTAssertEqual(e.column, 4)
            XCTAssertEqual(e.byteOffset, 3)
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    // MARK: - The header row is the first row

    func testHeaderRowIsTheFirstRow() throws {
        let rows = try parse("h1,h2\nv1,v2")
        XCTAssertEqual(rows.first, ["h1", "h2"])
        XCTAssertEqual(rows.count, 2)
    }

    // MARK: - The input must be valid UTF-8

    func testInvalidUTF8IsAnError() {
        do {
            _ = try CSV.parse(Data([0xFF, 0xFE]))
            XCTFail("expected invalidUTF8")
        } catch let e as CSVError where e.kind == .invalidUTF8 {
            // expected
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    func testMultibyteCharactersArePreserved() throws {
        XCTAssertEqual(try parse("é,€"), [["é", "€"]])
    }

    // MARK: - Error positions count columns in scalars, not bytes

    func testErrorColumnCountsScalars() {
        do {
            _ = try parse("a,é\"b")
            XCTFail("expected quoteInUnquotedField")
        } catch let e as CSVError where e.kind == .quoteInUnquotedField {
            XCTAssertEqual(e.line, 1)
            XCTAssertEqual(e.column, 4) // a=1, ,=2, é=3, "=4
            XCTAssertEqual(e.byteOffset, 4) // é is two bytes
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    // MARK: - A BOM at the start of the input is an error (decision 0001)

    func testBOMIsAnError() {
        do {
            _ = try CSV.parse("\u{FEFF}a,b")
            XCTFail("expected byteOrderMark")
        } catch let e as CSVError where e.kind == .byteOrderMark {
            XCTAssertEqual(e.line, 1)
            XCTAssertEqual(e.column, 1)
            XCTAssertEqual(e.byteOffset, 0)
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    // MARK: - Empty input

    func testEmptyInputHasNoRows() throws {
        XCTAssertEqual(try parse(""), [])
    }

    func testLoneLineBreakIsOneEmptyField() throws {
        XCTAssertEqual(try parse("\n"), [[""]])
    }
}
