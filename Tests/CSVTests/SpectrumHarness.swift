import Foundation
import XCTest
@testable import CSV

/// One case of the vendored csv-spectrum suite: the raw CSV bytes and the
/// expected rows as header-name to value maps (order independent).
struct SpectrumCase {
    let name: String
    let csvData: Data
    let expected: [[String: String]]
}

/// Loads and runs the vendored csv-spectrum suite.
///
/// The suite is the conformance oracle for M1: every case must parse and
/// match its expected JSON — except the cases in `strictModeFailures`,
/// which are listed (never skipped) as expected to fail in strict mode and
/// must pass in lenient mode once M2 lands.
enum SpectrumHarness {
    /// Cases that are not valid strict CSV (decision 0002). Each must fail
    /// in strict mode with exactly the listed error kind, and must pass in
    /// lenient mode after M2.
    static let strictModeFailures: [String: CSVError.Kind] = [
        "location_coordinates.csv": .quoteInUnquotedField,
    ]

    struct SuiteError: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }

    /// Loads every case from the bundled `csv-spectrum` resource directory.
    /// The suite is vendored flat: each `NAME.csv` next to its `NAME.json`.
    static func loadAll() throws -> [SpectrumCase] {
        guard let root = Bundle.module.url(forResource: "csv-spectrum", withExtension: nil) else {
            throw SuiteError(message: "csv-spectrum resource directory not found in bundle")
        }
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: root.path) else {
            throw SuiteError(message: "could not list \(root.path)")
        }
        let names = entries.filter { $0.hasSuffix(".csv") }.sorted()
        guard !names.isEmpty else {
            throw SuiteError(message: "no .csv files found in \(root.path)")
        }
        var cases: [SpectrumCase] = []
        for name in names {
            let csvURL = root.appendingPathComponent(name)
            let jsonName = String(name.dropLast(4)) + ".json"
            let jsonURL = root.appendingPathComponent(jsonName)
            guard let csvData = try? Data(contentsOf: csvURL) else {
                throw SuiteError(message: "could not read \(csvURL.path)")
            }
            guard let jsonData = try? Data(contentsOf: jsonURL) else {
                throw SuiteError(message: "could not read \(jsonURL.path)")
            }
            let expected = try decodeExpected(jsonData)
            cases.append(SpectrumCase(name: name, csvData: csvData, expected: expected))
        }
        return cases
    }

    /// The suite's JSON is an array of objects, except
    /// `location_coordinates.json`, which is a single object.
    private static func decodeExpected(_ data: Data) throws -> [[String: String]] {
        if let rows = try? JSONDecoder().decode([[String: String]].self, from: data) {
            return rows
        }
        if let row = try? JSONDecoder().decode([String: String].self, from: data) {
            return [row]
        }
        throw SuiteError(message: "expected JSON is neither an array of objects nor a single object")
    }

    /// Compares parsed rows (first row is the header) against the expected
    /// rows. Returns `nil` on success, or a message describing the first
    /// mismatch.
    static func compare(parsed: [[String]], expected: [[String: String]]) -> String? {
        guard let header = parsed.first else {
            return "no rows parsed"
        }
        let dataRows = parsed.dropFirst()
        guard dataRows.count == expected.count else {
            return "row count \(dataRows.count) != expected \(expected.count)"
        }
        for (i, row) in dataRows.enumerated() {
            guard row.count == header.count else {
                return "row \(i + 1) is ragged: \(row.count) fields, header has \(header.count)"
            }
            var actual: [String: String] = [:]
            for (j, field) in row.enumerated() {
                actual[header[j]] = field
            }
            guard actual.count == expected[i].count else {
                return "row \(i + 1): keys \(actual.keys.sorted()) != expected \(expected[i].keys.sorted())"
            }
            for (key, want) in expected[i] {
                guard let got = actual[key], got == want else {
                    return "row \(i + 1) field \(key): got \(actual[key].map { "\"\($0)\"" } ?? "missing"), want \"\(want)\""
                }
            }
        }
        return nil
    }
}
