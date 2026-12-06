import Foundation

/// Encodes flat `Codable` types into CSV.
///
/// The header row is the type's `CodingKeys` in declaration order; each value
/// becomes one data row. A `nil` optional is written as an empty field. The
/// output uses the configured dialect.
public struct CSVEncoder: Sendable {
    /// How `Bool` values are spelled in the output.
    public struct BoolStrategy: Equatable, Sendable {
        /// The text of a true field. Defaults to `"true"`.
        public var trueString: String
        /// The text of a false field. Defaults to `"false"`.
        public var falseString: String
        public init(trueString: String = "true", falseString: String = "false") {
            self.trueString = trueString
            self.falseString = falseString
        }
    }

    /// How `Date` values are spelled in the output.
    public enum DateStrategy: Equatable, Sendable {
        /// ISO 8601, e.g. `2026-12-02T17:30:00Z`.
        case iso8601
        /// ISO 8601 with fractional seconds, e.g. `2026-12-02T17:30:00.123Z`.
        case iso8601WithFractionalSeconds
        /// A `DateFormatter` format string, e.g. `"yyyy-MM-dd"`.
        case formatted(String)
        /// Whole seconds since 2001-01-01T00:00:00Z (Foundation's reference
        /// date), as 0.1.0 wrote and read them. Despite the name this is not
        /// Unix time; it is kept so files from 0.1.0 still read correctly.
        /// Use `secondsSince1970` for Unix time.
        case unixTimestamp
        /// Unix time: whole seconds since 1970-01-01T00:00:00Z.
        case secondsSince1970
    }

    /// The dialect the output is written with. Defaults to strict RFC 4180.
    public let dialect: Dialect
    /// How `Bool` fields are written. Defaults to `true`/`false`.
    public let bool: BoolStrategy
    /// How `Date` fields are written. Defaults to ISO 8601.
    public let date: DateStrategy
    /// Whether to defuse spreadsheet formula injection. Defaults to `false`.
    ///
    /// Spreadsheet programs run a cell that starts with `=`, `+`, `-`, `@`,
    /// tab or CR as a formula, so an attacker-controlled string such as
    /// `=cmd|' /C calc'!A0` can run commands when a user opens the exported
    /// file. When this is `true`, every text field that starts with one of
    /// those characters gets a leading apostrophe (`'`), which spreadsheets
    /// treat as "text, not a formula". Fields that are plain numbers
    /// (`-5`, `+1.5`) are left alone. This changes the data: a reader gets
    /// `'=1+1` back, not `=1+1`. It is off by default so that
    /// `CSVDecoder(CSVEncoder(x)) == x`; turn it on when exporting
    /// untrusted text for people to open in a spreadsheet.
    public let sanitizeFormulas: Bool

    public init(
        dialect: Dialect = Dialect(),
        bool: BoolStrategy = BoolStrategy(),
        date: DateStrategy = .iso8601,
        sanitizeFormulas: Bool = false
    ) {
        self.dialect = dialect
        self.bool = bool
        self.date = date
        self.sanitizeFormulas = sanitizeFormulas
    }

    /// Prefixes a field that a spreadsheet would run as a formula. Plain
    /// decimal numbers (`-5`, `+1.5`, `-1e5`) are left alone; `Double`'s
    /// other spellings (`-inf`, `-nan`, `-0x1p3`) are not plain numbers.
    static func sanitized(_ field: String) -> String {
        guard let first = field.unicodeScalars.first else { return field }
        guard "=+-@\t\r".unicodeScalars.contains(first) else { return field }
        if isPlainNumber(field) { return field }
        return "'" + field
    }

    /// `[+-]? (digits [. digits?] | . digits) ([eE] [+-]? digits)?`
    static func isPlainNumber(_ field: String) -> Bool {
        let b = Array(field.utf8)
        var k = 0
        func digits() -> Int {
            let s = k
            while k < b.count, (0x30...0x39).contains(b[k]) { k += 1 }
            return k - s
        }
        if k < b.count, b[k] == 0x2B || b[k] == 0x2D { k += 1 }
        var mantissa = digits()
        if k < b.count, b[k] == 0x2E { k += 1; mantissa += digits() }
        guard mantissa > 0 else { return false }
        if k < b.count, b[k] == 0x65 || b[k] == 0x45 {
            k += 1
            if k < b.count, b[k] == 0x2B || b[k] == 0x2D { k += 1 }
            guard digits() > 0 else { return false }
        }
        return k == b.count
    }

    /// Encodes `values` into CSV bytes (UTF-8).
    ///
    /// The header is the type's `CodingKeys` in declaration order. Every
    /// column is pre-seeded as an empty field before each value is encoded, so
    /// a `nil` optional (which synthesized `Codable` omits) still appears as an
    /// empty field. The output uses the configured dialect.
    public func encode<T: Encodable>(_ values: [T]) throws -> Data {
        guard let first = values.first else {
            return Data()
        }
        // The header is the type's CodingKeys in declaration order.
        let header = codingKeys(of: first)
        var rows: [[String]] = []
        for value in values {
            let row = try encodeRow(value, header: header)
            var fields: [String] = []
            fields.reserveCapacity(header.count)
            for key in header {
                let field = row[key] ?? ""
                fields.append(sanitizeFormulas ? CSVEncoder.sanitized(field) : field)
            }
            rows.append(fields)
        }
        return CSV.write(header: header, rows: rows, dialect: dialect)
    }

    /// The column names for a value, in declaration order.
    ///
    /// `Mirror` reflects the value's stored properties in declaration order and
    /// includes `nil` optionals, so every column is present even when the value
    /// omits it. This matches the type's `CodingKeys` for standard structs,
    /// which is what the ROADMAP means by "columns by … CodingKeys".
    private func codingKeys<T: Encodable>(of value: T) -> [String] {
        Mirror(reflecting: value).children.compactMap { $0.label }
    }

    /// Encodes one value into its field strings. `header` is pre-seeded as
    /// empty fields so every column is present even when the value omits it.
    private func encodeRow<T: Encodable>(_ value: T, header: [String]) throws -> [String: String] {
        let encoder = RowEncoder(bool: bool, date: date)
        for key in header {
            encoder.keyOrder.append(key)
            encoder.fields[key] = ""
        }
        try value.encode(to: encoder)
        return encoder.fields
    }
}
