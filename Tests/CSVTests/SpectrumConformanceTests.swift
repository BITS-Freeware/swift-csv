import XCTest
@testable import CSV

final class SpectrumConformanceTests: XCTestCase {
    func testSuiteLoads() throws {
        let cases = try SpectrumHarness.loadAll()
        XCTAssertEqual(cases.count, 12, "the vendored suite has 12 cases")
        for c in cases {
            XCTAssertFalse(c.csvData.isEmpty, "\(c.name) is empty")
            XCTAssertFalse(c.expected.isEmpty, "\(c.name) has no expected rows")
        }
    }

    func testAllCasesParseAndMatchTheirExpectedJSON() throws {
        for c in try SpectrumHarness.loadAll() {
            if let expectedKind = SpectrumHarness.strictModeFailures[c.name] {
                // Listed, not skipped: strict mode must reject it with
                // exactly this error (decision 0002).
                do {
                    _ = try CSV.parse(c.csvData)
                    XCTFail("\(c.name): expected strict failure \(expectedKind), but it parsed")
                } catch let error as CSVError where error.kind == expectedKind {
                    // expected
                } catch {
                    XCTFail("\(c.name): expected \(expectedKind), got \(error)")
                }
                continue
            }
            do {
                let rows = try CSV.parse(c.csvData)
                if let mismatch = SpectrumHarness.compare(parsed: rows, expected: c.expected) {
                    XCTFail("\(c.name): \(mismatch)")
                }
            } catch let error as CSVError {
                XCTFail("\(c.name): failed to parse: \(error)")
            }
        }
    }
}
