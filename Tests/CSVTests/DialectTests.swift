import XCTest
@testable import CSV

/// M2: every dialect option and every lenient rule.
///
/// Each lenient rule is tested as a pair: strict mode rejects the input with
/// the right error kind, and lenient mode accepts it and records the matching
/// warning. Dialect options are tested for their effect on parsing.
final class DialectTests: XCTestCase {
    private func strict(_ s: String) throws -> [[String]] {
        try CSV.parse(s, dialect: Dialect(lenient: false))
    }
    private func strict(_ s: String, dialect: Dialect) throws -> [[String]] {
        try CSV.parse(s, dialect: dialect)
    }
    private func lenient(_ s: String) throws -> CSV.ParseResult {
        try CSV.parseWithWarnings(s, dialect: Dialect(lenient: true))
    }
    private func lenient(_ s: String, dialect: Dialect) throws -> CSV.ParseResult {
        try CSV.parseWithWarnings(s, dialect: dialect)
    }

    // MARK: - Delimiter

    func testCustomDelimiter() throws {
        // With the default (comma) dialect, `;` is just content.
        XCTAssertEqual(try CSV.parse("a;b;c"), [["a;b;c"]])
        // With a semicolon dialect, it splits.
        XCTAssertEqual(try CSV.parse("a;b;c", dialect: Dialect(delimiter: ";".unicodeScalars.first!)),
                       [["a", "b", "c"]])
    }

    func testMultibyteDelimiter() throws {
        // A two-scalar delimiter is not allowed (single scalar only); use a
        // single multibyte scalar such as the em dash.
        let em = "\u{2014}".unicodeScalars.first!
        XCTAssertEqual(try strict("a\u{2014}b\u{2014}c", dialect: Dialect(delimiter: em)),
                       [["a", "b", "c"]])
    }

    func testDelimiterCannotBeLineBreak() {
        XCTAssertThrowsError(try strict("a\nb", dialect: Dialect(delimiter: "\n".unicodeScalars.first!))) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .invalidDialect)
        }
    }

    func testDelimiterCannotBeQuote() {
        XCTAssertThrowsError(try strict("a\"b", dialect: Dialect(delimiter: "\"".unicodeScalars.first!))) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .invalidDialect)
        }
    }

    // MARK: - Quote

    func testCustomQuote() throws {
        let sq = "'".unicodeScalars.first!
        XCTAssertEqual(try strict("a,'b c',d", dialect: Dialect(quote: sq)),
                       [["a", "b c", "d"]])
    }

    func testQuoteCannotBeLineBreak() {
        XCTAssertThrowsError(try strict("a", dialect: Dialect(quote: "\r".unicodeScalars.first!))) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .invalidDialect)
        }
    }

    // MARK: - Record end

    func testRecordEndDoesNotAffectReading() throws {
        // The reader accepts CRLF, LF and bare-CR record ends regardless of
        // the dialect's recordEnd (which is a writer concern).
        XCTAssertEqual(try strict("a,b\r\nc,d"), [["a", "b"], ["c", "d"]])
        XCTAssertEqual(try strict("a,b\nc,d"), [["a", "b"], ["c", "d"]])
    }

    // MARK: - BOM

    func testBOMRejectedByDefault() {
        XCTAssertThrowsError(try strict("\u{FEFF}a,b")) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .byteOrderMark)
        }
    }

    func testBOMStrippedSilently() throws {
        XCTAssertEqual(try strict("\u{FEFF}a,b", dialect: Dialect(bom: .strip)),
                       [["a", "b"]])
    }

    func testBOMStrippedWithWarning() throws {
        let r = try lenient("\u{FEFF}a,b", dialect: Dialect(bom: .stripWithWarning, lenient: true))
        XCTAssertEqual(r.rows, [["a", "b"]])
        XCTAssertEqual(r.warnings.map { $0.kind }, [.byteOrderMark])
    }

    // MARK: - Trim

    func testTrimDisabledByDefault() throws {
        XCTAssertEqual(try strict(" a , b "), [[" a ", " b "]])
    }

    func testTrimEnabled() throws {
        XCTAssertEqual(try strict(" a , b ", dialect: Dialect(trim: true)),
                       [["a", "b"]])
    }

    func testTrimDoesNotAffectQuotedFields() throws {
        XCTAssertEqual(try strict("\" a , b \"", dialect: Dialect(trim: true)),
                       [[" a , b "]])
    }

    // MARK: - Lenient: quote in unquoted field

    func testQuoteInUnquotedField() throws {
        // Strict rejects.
        XCTAssertThrowsError(try strict("a\"b,c")) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .quoteInUnquotedField)
        }
        // Lenient accepts and warns, keeping the quote as content.
        let r = try lenient("a\"b,c")
        XCTAssertEqual(r.rows, [["a\"b", "c"]])
        XCTAssertEqual(r.warnings.map { $0.kind }, [.quoteInUnquotedField])
    }

    // MARK: - Lenient: unclosed quote

    func testUnclosedQuote() throws {
        XCTAssertThrowsError(try strict("\"abc")) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .unclosedQuote)
        }
        let r = try lenient("\"abc")
        XCTAssertEqual(r.rows, [["abc"]])
        XCTAssertEqual(r.warnings.map { $0.kind }, [.unclosedQuote])
    }

    // MARK: - Lenient: text after closing quote

    func testTextAfterClosingQuote() throws {
        XCTAssertThrowsError(try strict("\"a\"x")) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .textAfterClosingQuote)
        }
        let r = try lenient("\"a\"x")
        XCTAssertEqual(r.rows, [["ax"]])
        XCTAssertEqual(r.warnings.map { $0.kind }, [.textAfterClosingQuote])
    }

    // MARK: - Lenient: bare carriage return

    func testBareCarriageReturn() throws {
        XCTAssertThrowsError(try strict("a,b\rc,d")) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .bareCarriageReturn)
        }
        let r = try lenient("a,b\rc,d")
        XCTAssertEqual(r.rows, [["a", "b"], ["c", "d"]])
        XCTAssertEqual(r.warnings.map { $0.kind }, [.bareCarriageReturn])
    }

    // MARK: - Lenient: ragged row

    func testRaggedRow() throws {
        XCTAssertThrowsError(try strict("a,b\nc")) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .raggedRow)
        }
        let r = try lenient("a,b\nc")
        XCTAssertEqual(r.rows, [["a", "b"], ["c"]])
        XCTAssertEqual(r.warnings.map { $0.kind }, [.raggedRow])
    }

    // MARK: - Lenient: no warnings on clean input

    func testCleanInputHasNoWarnings() throws {
        let r = try lenient("a,b\nc,d")
        XCTAssertEqual(r.rows, [["a", "b"], ["c", "d"]])
        XCTAssertTrue(r.warnings.isEmpty)
    }

    // MARK: - Strict mode never reports warnings

    func testStrictParseHasNoWarnings() throws {
        let r = try CSV.parseWithWarnings("a,b\nc,d", dialect: Dialect(lenient: false))
        XCTAssertTrue(r.warnings.isEmpty)
    }
}

/// The vendored `location_coordinates.csv` is a strict-mode failure (decision
/// 0002); it must parse and match its expected JSON in lenient mode.
final class LenientSpectrumTests: XCTestCase {
    func testLocationCoordinatesParsesLenient() throws {
        let cases = try SpectrumHarness.loadAll()
        let c = cases.first { $0.name == "location_coordinates.csv" }
        XCTAssertNotNil(c, "location_coordinates.csv not found in the suite")
        guard let c else { return }

        // Strict still rejects it.
        XCTAssertThrowsError(try CSV.parse(c.csvData)) {
            XCTAssertEqual(($0 as? CSVError)?.kind, .quoteInUnquotedField)
        }

        // Lenient accepts it and records one warning per stray quote (the
        // coordinate field contains two).
        let r = try CSV.parseWithWarnings(c.csvData, dialect: Dialect(lenient: true))
        XCTAssertEqual(r.warnings.map { $0.kind },
                       [.quoteInUnquotedField, .quoteInUnquotedField])
        XCTAssertEqual(r.rows.count, 2)
        guard let header = r.rows.first, let row = r.rows.dropFirst().first else {
            return XCTFail("expected a header and one data row")
        }

        // The field that exercises the lenient rule is the one with stray
        // quotes; it must match the JSON exactly.
        let coordIdx = header.firstIndex(of: "Location Coordinates")
        XCTAssertNotNil(coordIdx)
        if let coordIdx {
            XCTAssertEqual(row[coordIdx], c.expected[0]["Location Coordinates"])
        }

        // The remaining fields match the JSON, except the phone number, which
        // is a known upstream data inconsistency: the vendored CSV says
        // "2095257564" while its own JSON says "1234567890" (verified against
        // upstream max-mapper/csv-spectrum). The parser is correct; the data
        // pair disagrees.
        let phoneIdx = header.firstIndex(of: "Contact Phone Number")
        for (i, name) in header.enumerated() where i != coordIdx && i != phoneIdx {
            XCTAssertEqual(row[i], c.expected[0][name], "field \(name) mismatch")
        }
    }
}
