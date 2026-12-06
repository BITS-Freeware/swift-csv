import Foundation

/// A single data row of a parsed table: the field values plus the header
/// names, so a field can be looked up by column index or by name.
public struct Row: Sendable {
    /// The header names, in column order. Empty when the table has no header.
    public let header: [String]
    /// The field values, in column order.
    public let fields: [String]

    init(header: [String], fields: [String]) {
        self.header = header
        self.fields = fields
    }

    /// The value at column `index`, or `nil` when `index` is out of range.
    public subscript(index: Int) -> String? {
        guard index >= 0, index < fields.count else { return nil }
        return fields[index]
    }

    /// The value of the first column named `name`, or `nil` when no column
    /// has that name or the row has no field at that column.
    public func field(named name: String) -> String? {
        guard let index = header.firstIndex(of: name) else { return nil }
        return self[index]
    }
}

extension CSV {
    /// How the header of a table is determined.
    public enum HeaderMode: Equatable, Sendable {
        /// The first row of the input is the header (the default).
        case firstRow
        /// The header is supplied; every input row is a data row.
        case supplied([String])
        /// The input has no header; rows are looked up by index only.
        case none
    }

    /// A parsed table: the header names, the data rows, and the warnings a
    /// lenient reader recorded. In strict mode `warnings` holds at most the
    /// byte order mark warning that `BOMHandling.stripWithWarning` asks for.
    public struct Table: Sendable {
        /// The header names, in column order. Empty when the table has no header.
        public let header: [String]
        /// The data rows, each carrying the header for name lookups.
        public let rows: [Row]
        /// Warnings recorded by the lenient reader (empty in strict mode).
        public let warnings: [CSVWarning]
    }

    /// Parses `data` (UTF-8) as a table with the given header mode and
    /// returns the header, the data rows, and any lenient-mode warnings.
    ///
    /// Duplicate or empty header names are an error in strict mode and a
    /// warning in lenient mode. A row whose field count differs from the
    /// header's is an error in strict mode and a warning in lenient mode
    /// (the parser already reports this as `raggedRow`).
    public static func parseTable(
        _ data: Data,
        header: HeaderMode = .firstRow,
        dialect: Dialect = Dialect()
    ) throws -> Table {
        let result = try parseWithWarnings(data, dialect: dialect)
        return try buildTable(result, header: header, dialect: dialect)
    }

    /// Parses `text` as a table. The string is encoded to UTF-8 first, so
    /// the byte offsets in errors are offsets into that encoding.
    public static func parseTable(
        _ text: String,
        header: HeaderMode = .firstRow,
        dialect: Dialect = Dialect()
    ) throws -> Table {
        let result = try parseWithWarnings(text, dialect: dialect)
        return try buildTable(result, header: header, dialect: dialect)
    }

    private static func buildTable(
        _ result: ParseResult,
        header: HeaderMode,
        dialect: Dialect
    ) throws -> Table {
        let rows = result.rows
        var warnings = result.warnings

        let headerNames: [String]
        let dataRows: [[String]]
        switch header {
        case .firstRow:
            guard let first = rows.first else {
                return Table(header: [], rows: [], warnings: warnings)
            }
            headerNames = first
            dataRows = Array(rows.dropFirst())
        case .supplied(let names):
            headerNames = names
            dataRows = rows
        case .none:
            headerNames = []
            dataRows = rows
        }

        // Report duplicate and empty header names.
        try validateHeader(headerNames, dialect: dialect, warnings: &warnings)

        // A supplied header must match the width of the data.
        if case .supplied(let names) = header,
           let first = dataRows.first,
           first.count != names.count {
            if dialect.lenient {
                warnings.append(CSVWarning(kind: .raggedRow))
            } else {
                throw CSVError(kind: .raggedRow, message: "header has \(names.count) names, first row has \(first.count) fields")
            }
        }

        let tableRows = dataRows.map { Row(header: headerNames, fields: $0) }
        return Table(header: headerNames, rows: tableRows, warnings: warnings)
    }

    /// Reports duplicate and empty header names: an error in strict mode,
    /// a warning in lenient mode.
    private static func validateHeader(
        _ names: [String],
        dialect: Dialect,
        warnings: inout [CSVWarning]
    ) throws {
        guard !names.isEmpty else { return }
        var seen = Set<String>()
        for (i, name) in names.enumerated() {
            if name.isEmpty {
                if dialect.lenient {
                    warnings.append(CSVWarning(kind: .emptyHeaderName, line: 1, column: i + 1))
                } else {
                    throw CSVError(kind: .emptyHeaderName, line: 1, column: i + 1)
                }
            }
            if !seen.insert(name).inserted {
                if dialect.lenient {
                    warnings.append(CSVWarning(kind: .duplicateHeaderName, line: 1, column: i + 1))
                } else {
                    throw CSVError(kind: .duplicateHeaderName, line: 1, column: i + 1)
                }
            }
        }
    }
}
