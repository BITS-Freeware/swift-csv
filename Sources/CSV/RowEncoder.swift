import Foundation

/// The `Encoder` handed to a value's `encode(to:)`. It is a class so the keyed
/// container (a value type) can share its mutable state. It records the keys
/// in the order they are first encoded (the type's `CodingKeys` declaration
/// order) and the field string for each. This fixes the header and the row.
final class RowEncoder: Encoder {
    let bool: CSVEncoder.BoolStrategy
    let date: CSVEncoder.DateStrategy

    /// The keys in the order they were first encoded.
    var keyOrder: [String] = []
    /// The field string for each key.
    var fields: [String: String] = [:]

    var codingPath: [CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    init(bool: CSVEncoder.BoolStrategy, date: CSVEncoder.DateStrategy) {
        self.bool = bool
        self.date = date
    }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        KeyedEncodingContainer(RowKeyedEncodingContainer<Key>(encoder: self))
    }

    func unkeyedContainer() -> UnkeyedEncodingContainer {
        PoisonUnkeyed()
    }

    func singleValueContainer() -> SingleValueEncodingContainer {
        PoisonSingle()
    }
}

/// The keyed container for one row. Each scalar `encode` records the field
/// string; `encodeNil` records an empty field; nested containers are rejected
/// via poison containers (the non-throwing protocol methods cannot throw).
struct RowKeyedEncodingContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let encoder: RowEncoder
    var codingPath: [CodingKey] { [] }

    /// Records `key` in first-seen order and returns its field slot.
    @discardableResult
    func record(_ key: Key) -> String {
        let name = key.stringValue
        if encoder.fields[name] == nil {
            encoder.keyOrder.append(name)
            encoder.fields[name] = ""
        }
        return name
    }

    // MARK: - Scalar encodes

    mutating func encode(_ value: Bool, forKey key: Key) throws {
        encoder.fields[record(key)] = value ? encoder.bool.trueString : encoder.bool.falseString
    }

    mutating func encode(_ value: String, forKey key: Key) throws {
        encoder.fields[record(key)] = value
    }

    mutating func encode(_ value: Double, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }

    mutating func encode(_ value: Float, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }

    mutating func encode(_ value: Int, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }

    mutating func encode(_ value: Int8, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }
    mutating func encode(_ value: Int16, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }
    mutating func encode(_ value: Int32, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }
    mutating func encode(_ value: Int64, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }
    mutating func encode(_ value: UInt, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }
    mutating func encode(_ value: UInt8, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }
    mutating func encode(_ value: UInt16, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }
    mutating func encode(_ value: UInt32, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }
    mutating func encode(_ value: UInt64, forKey key: Key) throws {
        encoder.fields[record(key)] = String(describing: value)
    }

    mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        try setField(record(key), value)
    }

    /// Synthesized `Codable` uses `if let` + a concrete `encode` for optional
    /// properties, so a nil optional calls nothing and its key is never
    /// recorded. Hand-written `encode(to:)` implementations may instead call
    /// `encodeIfPresent`, so we override it to write an empty field (recording
    /// the key) for nil. The encoder also pre-seeds every `CodingKey`, which
    /// covers the synthesized case.
    mutating func encodeIfPresent<T: Encodable>(_ value: T?, forKey key: Key) throws {
        guard let value = value else {
            encoder.fields[record(key)] = ""
            return
        }
        try setField(record(key), value)
    }

    /// Writes `value` (any supported scalar) into the field slot `name`.
    /// The generic `encode` and `encodeIfPresent` both route through here, so
    /// the type dispatch lives in exactly one place.
    private func setField<T: Encodable>(_ name: String, _ value: T) throws {
        if T.self == Bool.self {
            encoder.fields[name] = (value as! Bool) ? encoder.bool.trueString : encoder.bool.falseString
        } else if T.self == String.self {
            encoder.fields[name] = value as! String
        } else if T.self == Int.self {
            encoder.fields[name] = String(describing: value as! Int)
        } else if T.self == Int8.self {
            encoder.fields[name] = String(describing: value as! Int8)
        } else if T.self == Int16.self {
            encoder.fields[name] = String(describing: value as! Int16)
        } else if T.self == Int32.self {
            encoder.fields[name] = String(describing: value as! Int32)
        } else if T.self == Int64.self {
            encoder.fields[name] = String(describing: value as! Int64)
        } else if T.self == UInt.self {
            encoder.fields[name] = String(describing: value as! UInt)
        } else if T.self == UInt8.self {
            encoder.fields[name] = String(describing: value as! UInt8)
        } else if T.self == UInt16.self {
            encoder.fields[name] = String(describing: value as! UInt16)
        } else if T.self == UInt32.self {
            encoder.fields[name] = String(describing: value as! UInt32)
        } else if T.self == UInt64.self {
            encoder.fields[name] = String(describing: value as! UInt64)
        } else if T.self == Double.self {
            encoder.fields[name] = String(describing: value as! Double)
        } else if T.self == Float.self {
            encoder.fields[name] = String(describing: value as! Float)
        } else if T.self == Decimal.self {
            encoder.fields[name] = String(describing: value as! Decimal)
        } else if T.self == Date.self {
            encoder.fields[name] = try encodeDate(value as! Date, name)
        } else {
            throw CSVError(kind: .notFlat, message: "\(name) is not a flat type (nested types are not supported)")
        }
    }

    /// Formats a `Date` using the configured strategy.
    func encodeDate(_ date: Date, _ name: String) throws -> String {
        switch encoder.date {
        case .iso8601:
            return ISO8601DateFormatter().string(from: date)
        case .iso8601WithFractionalSeconds:
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f.string(from: date)
        case .formatted(let format):
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = format
            return f.string(from: date)
        case .unixTimestamp, .secondsSince1970:
            let t = encoder.date == .unixTimestamp
                ? date.timeIntervalSinceReferenceDate : date.timeIntervalSince1970
            guard t.isFinite, let secs = Int64(exactly: t.rounded(.towardZero)) else {
                throw CSVError(kind: .invalidField, message: "\(name): date \(t) is not a whole number of seconds that fits in Int64")
            }
            return String(secs)
        }
    }

    // MARK: - Nil and nested

    mutating func encodeNil(forKey key: Key) throws {
        // A nil optional is written as an empty field.
        encoder.fields[record(key)] = ""
    }

    func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) -> KeyedEncodingContainer<NestedKey> {
        KeyedEncodingContainer(PoisonKeyed<NestedKey>())
    }

    func nestedUnkeyedContainer(forKey key: Key) -> UnkeyedEncodingContainer {
        PoisonUnkeyed()
    }

    func superEncoder() -> Encoder {
        PoisonEncoder()
    }
    func superEncoder(forKey key: Key) -> Encoder {
        PoisonEncoder()
    }
}
