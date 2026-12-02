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

    func testAllCasesRunAndMatchTheExpectedFailureList() throws {
        for c in try SpectrumHarness.loadAll() {
            do {
                let rows = try CSV.parse(c.csvData)
                if SpectrumHarness.expectedFailuresM0.contains(c.name) {
                    let mismatch = SpectrumHarness.compare(parsed: rows, expected: c.expected)
                    XCTFail("\(c.name): parser succeeded but is still listed in expectedFailuresM0"
                        + (mismatch.map { "; also mismatch: \($0)" } ?? ""))
                } else if let mismatch = SpectrumHarness.compare(parsed: rows, expected: c.expected) {
                    XCTFail("\(c.name): \(mismatch)")
                }
            } catch let error as CSVError {
                if SpectrumHarness.expectedFailuresM0.contains(c.name) {
                    XCTAssertEqual(error.kind, .notImplemented,
                        "\(c.name): expected notImplemented while listed as failing, got \(error.kind)")
                } else {
                    XCTFail("\(c.name): not in the failure list but failed: \(error)")
                }
            }
        }
    }
}
