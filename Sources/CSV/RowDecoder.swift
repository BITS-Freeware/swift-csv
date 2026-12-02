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
        guard let idx = columnIndex(for: key) else { return true }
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

    func decode(_ type: Int.Type, forKey key: Key) throws -> Int {
        let raw = try rawField(for: key)
        guard let v = Int(raw) else {
            throw CSVError(kind: .invalidField, line: line, message: "row \(line): \(key.stringValue) is not an Int (got \(raw))")
        }
        return v
    }

    func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 {
        Int8(try decode(Int.self, forKey: key))
    }
    func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 {
        Int16(try decode(Int.self, forKey: key))
    }
    func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 {
        Int32(try decode(Int.self, forKey: key))
    }
    func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 {
        Int64(try decode(Int.self, forKey: key))
    }
    func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt {
        let raw = try rawField(for: key)
        guard let v = UInt(raw) else {
            throw CSVError(kind: .invalidField, line: line, message: "row \(line): \(key.stringValue) is not a UInt (got \(raw))")
        }
        return v
    }
    func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 {
        UInt8(try decode(UInt.self, forKey: key))
    }
    func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 {
        UInt16(try decode(UInt.self, forKey: key))
    }
    func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 {
        UInt32(try decode(UInt.self, forKey: key))
    }
    func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 {
        UInt64(try decode(UInt.self, forKey: key))
    }

    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        // The scalar types above are handled by their concrete overloads.
        // Anything else (a nested struct, an array, ...) is not flat.
        if T.self == Decimal.self {
            let raw = try rawField(for: key)
            guard let v = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) else {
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
