import Foundation

/// Decodes CSV into flat `Codable` types.
///
/// A flat type is a struct whose `CodingKeys` are all scalar: `String`,
/// `Int`, `Double`, `Bool`, `Decimal`, `Date`, or an optional of one of
/// those. Columns are matched to `CodingKeys` by the header name (the
/// header row of the input), so the input must carry a header. Each data
/// row becomes one value of the type; `decode` returns all of them.
///
/// Nested types (a struct or array inside the row type) are rejected with a
/// clear error, because CSV has no nesting.
public struct CSVDecoder: Sendable {
    /// How `Bool` values are spelled in the CSV.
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

    /// How `Date` values are spelled in the CSV.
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

    /// The dialect the input is parsed with. Defaults to strict RFC 4180.
    public let dialect: Dialect
    /// How `Bool` fields are read. Defaults to `true`/`false`.
    public let bool: BoolStrategy
    /// How `Date` fields are read. Defaults to ISO 8601.
    public let date: DateStrategy

    public init(
        dialect: Dialect = Dialect(),
        bool: BoolStrategy = BoolStrategy(),
        date: DateStrategy = .iso8601
    ) {
        self.dialect = dialect
        self.bool = bool
        self.date = date
    }

    /// Decodes every data row of `data` (UTF-8) into values of `T`.
    public func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> [T] {
        // Strict, like `CSV.parse(Data)`: invalid UTF-8 is an error, not
        // silently replaced with U+FFFD.
        guard CSV.isValidUTF8(Array(data)) else {
            throw CSVError(kind: .invalidUTF8)
        }
        return try decode(type, from: String(decoding: data, as: UTF8.self))
    }

    /// Decodes every data row of `text` into values of `T`.
    public func decode<T: Decodable>(_ type: T.Type, from text: String) throws -> [T] {
        let table = try CSV.parseTable(text, dialect: dialect)
        var values: [T] = []
        for (i, row) in table.rows.enumerated() {
            let line = i + 2 // the header is line 1
            let container = RowDecoder(
                header: table.header,
                fields: row.fields,
                line: line,
                dialect: dialect,
                bool: bool,
                date: date
            )
            do {
                values.append(try T(from: container))
            } catch let e as CSVError {
                throw e
            } catch let e {
                throw CSVError(kind: .notImplemented, message: "row \(line): \(e)")
            }
        }
        return values
    }
}
