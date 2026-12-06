import Foundation

/// The `Decoder` handed to a row type's `init(from:)`. It exposes the row's
/// fields as a keyed container whose keys are the header names, so a flat
/// `Codable` type is decoded column by column.
struct RowDecoder: Decoder {
    let header: [String]
    let fields: [String]
    let line: Int
    let dialect: Dialect
    let bool: CSVDecoder.BoolStrategy
    let date: CSVDecoder.DateStrategy

    var codingPath: [CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        KeyedDecodingContainer(RowKeyedContainer<Key>(
            header: header, fields: fields, line: line,
            dialect: dialect, bool: bool, date: date
        ))
    }

    func unkeyedContainer() throws -> UnkeyedDecodingContainer {
        throw CSVError(kind: .notFlat, message: "CSV rows are keyed by header name; unkeyed containers are not supported")
    }

    func singleValueContainer() throws -> SingleValueDecodingContainer {
        throw CSVError(kind: .notFlat, message: "CSV rows are keyed by header name; single-value containers are not supported")
    }
}

/// The keyed container for one row. Keys are matched to columns by their
/// string value (the header name). Every scalar type is decoded from the
/// matching field; nested containers are rejected.
struct RowKeyedContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
    let header: [String]
    let fields: [String]
    let line: Int
    let dialect: Dialect
    let bool: CSVDecoder.BoolStrategy
    let date: CSVDecoder.DateStrategy

    var codingPath: [CodingKey] { [] }
    var allKeys: [Key] { [] }

    func contains(_ key: Key) -> Bool {
        header.contains(key.stringValue)
    }

    func decodeNil(forKey key: Key) throws -> Bool {
        // A missing column, or a field missing from a short (lenient) row.
        guard let idx = columnIndex(for: key), idx < fields.count else { return true }
        return fields[idx].isEmpty
    }

    /// The column index for `key`, or `nil` when no header column matches.
    func columnIndex(for key: Key) -> Int? {
        header.firstIndex(of: key.stringValue)
    }

    /// The raw field for `key`, throwing a clear error when the column is
    /// missing.
    func rawField(for key: Key) throws -> String {
        guard let idx = columnIndex(for: key) else {
            throw CSVError(kind: .missingColumn, line: line, message: "row \(line): no column named \(key.stringValue)")
        }
        guard idx < fields.count else {
            // Only a lenient reader lets a short row through.
            throw CSVError(kind: .raggedRow, line: line, message: "row \(line): no field for column \(key.stringValue)")
        }
        return fields[idx]
    }

    // MARK: - Scalar decodes

    func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool {
        let raw = try rawField(for: key)
        if raw == bool.trueString { return true }
        if raw == bool.falseString { return false }
        throw CSVError(kind: .invalidField, line: line, message: "row \(line): \(key.stringValue) is not a Bool (got \(raw))")
    }

    func decode(_ type: String.Type, forKey key: Key) throws -> String {
        try rawField(for: key)
    }

    func decode(_ type: Double.Type, forKey key: Key) throws -> Double {
        let raw = try rawField(for: key)
        guard let v = Double(raw) else {
            throw CSVError(kind: .invalidField, line: line, message: "row \(line): \(key.stringValue) is not a Double (got \(raw))")
        }
        return v
    }

    func decode(_ type: Float.Type, forKey key: Key) throws -> Float {
        Float(try decode(Double.self, forKey: key))
    }

    func decode(_ type: Int.Type, forKey key: Key) throws -> Int { try integer(key) }
    func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { try integer(key) }
    func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { try integer(key) }
    func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { try integer(key) }
    func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 { try integer(key) }
    func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { try integer(key) }
    func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { try integer(key) }
    func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { try integer(key) }
    func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { try integer(key) }
    func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { try integer(key) }

    /// Parses the field as `T`, so a value outside `T`'s range is an
    /// `invalidField` error rather than a trapping conversion.
    private func integer<T: FixedWidthInteger>(_ key: Key) throws -> T {
        let raw = try rawField(for: key)
        guard let v = T(raw) else {
            throw CSVError(kind: .invalidField, line: line, message: "row \(line): \(key.stringValue) is not a valid \(T.self) (got \(raw))")
        }
        return v
    }

    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        // The scalar types above are handled by their concrete overloads.
        // Anything else (a nested struct, an array, ...) is not flat.
        if T.self == Decimal.self {
            let raw = try rawField(for: key)
            // `Decimal(string:)` accepts a valid prefix ("12abc" -> 12), so
            // check the whole field first.
            guard RowKeyedContainer.isDecimalLiteral(raw),
                  let v = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) else {
                throw CSVError(kind: .invalidField, line: line, message: "row \(line): \(key.stringValue) is not a Decimal (got \(raw))")
            }
            return v as! T
        }
        if T.self == Date.self {
            let raw = try rawField(for: key)
            guard let v = decodeDate(raw) else {
                throw CSVError(kind: .invalidField, line: line, message: "row \(line): \(key.stringValue) is not a Date (got \(raw))")
            }
            return v as! T
        }
        throw CSVError(kind: .notFlat, line: line, message: "row \(line): \(key.stringValue) is not a flat type (nested types are not supported)")
    }

    /// Whether `s` is a plain decimal literal: optional sign, ASCII digits
    /// with an optional point, optional exponent.
    static func isDecimalLiteral(_ s: String) -> Bool {
        var it = Array(s.utf8)[...]
        func digits() -> Int {
            var n = 0
            while let c = it.first, c >= 0x30, c <= 0x39 { it.removeFirst(); n += 1 }
            return n
        }
        if let c = it.first, c == 0x2B || c == 0x2D { it.removeFirst() }
        var mantissa = digits()
        if it.first == 0x2E {
            it.removeFirst()
            mantissa += digits()
        }
        guard mantissa > 0 else { return false }
        if let c = it.first, c == 0x65 || c == 0x45 {
            it.removeFirst()
            if let c = it.first, c == 0x2B || c == 0x2D { it.removeFirst() }
            guard digits() > 0 else { return false }
        }
        return it.isEmpty
    }

    /// Decodes a `Date` field using the configured strategy.
    func decodeDate(_ raw: String) -> Date? {
        switch date {
        case .iso8601:
            return ISO8601DateFormatter().date(from: raw)
        case .iso8601WithFractionalSeconds:
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f.date(from: raw)
        case .formatted(let format):
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = format
            return f.date(from: raw)
        case .unixTimestamp:
            guard let secs = Int64(raw) else { return nil }
            return Date(timeIntervalSinceReferenceDate: TimeInterval(secs))
        case .secondsSince1970:
            guard let secs = Int64(raw) else { return nil }
            return Date(timeIntervalSince1970: TimeInterval(secs))
        }
    }

    // MARK: - Nested containers (rejected)

    func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
        throw CSVError(kind: .notFlat, line: line, message: "row \(line): \(key.stringValue) is nested; nested types are not supported")
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> UnkeyedDecodingContainer {
        throw CSVError(kind: .notFlat, line: line, message: "row \(line): \(key.stringValue) is nested; nested types are not supported")
    }

    func superDecoder() throws -> Decoder {
        throw CSVError(kind: .notFlat, message: "CSV rows have no super type")
    }

    func superDecoder(forKey key: Key) throws -> Decoder {
        throw CSVError(kind: .notFlat, message: "CSV rows have no super type")
    }
}
