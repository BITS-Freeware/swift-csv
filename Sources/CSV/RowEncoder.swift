import Foundation

/// What every row of one `encode` call shares: the options, and the columns in
/// the order in which the rows first name them.
final class EncodingContext {
    let bool: CSVEncoder.BoolStrategy
    let dates: DateText
    let userInfo: [CodingUserInfoKey: Any]
    private(set) var header: [String] = []
    private var columns: [String: Int] = [:]
    /// The fields of the current row, by column.
    private(set) var fields: [String] = []
    /// The first request for something that a flat row can't hold. The
    /// methods of `Encoder` that make containers can't throw it themselves.
    var failure: CSVError?

    init(bool: CSVEncoder.BoolStrategy, dates: DateText, userInfo: [CodingUserInfoKey: Any]) {
        self.bool = bool
        self.dates = dates
        self.userInfo = userInfo
    }

    func startRow() { fields = [] }

    func setField(_ text: String, named name: String) {
        let column: Int
        if let known = columns[name] {
            column = known
        } else {
            column = header.count
            columns[name] = column
            header.append(name)
        }
        while fields.count <= column { fields.append("") }
        fields[column] = text
    }

    func fail(_ message: String) {
        if failure == nil { failure = CSVError(kind: .notFlat, message: message) }
    }
}

/// The `Encoder` handed to a value's `encode(to:)`.
struct RowEncoder: Encoder, SingleValueEncodingContainer {
    let context: EncodingContext

    var codingPath: [CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { context.userInfo }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        KeyedEncodingContainer(RowKeyedEncodingContainer<Key>(context: context))
    }

    func unkeyedContainer() -> UnkeyedEncodingContainer {
        context.fail("CSV rows are keyed; a row can't be a list")
        return RefusingUnkeyedContainer(context: context)
    }

    // A type that wraps the row type encodes the wrapped value as the row.
    func singleValueContainer() -> SingleValueEncodingContainer { self }

    func encodeNil() throws { throw CSVError(kind: .notFlat, message: "a row can't be nil") }

    func encode<T: Encodable>(_ value: T) throws {
        if FieldDecoder.isScalar(T.self) {
            throw CSVError(kind: .notFlat, message: "CSV rows are keyed; a row can't be a single \(T.self)")
        }
        try value.encode(to: self)
    }
}

/// The keyed container for one row: each key is a column.
struct RowKeyedEncodingContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let context: EncodingContext
    var codingPath: [CodingKey] { [] }

    mutating func encodeNil(forKey key: Key) throws {
        // A nil optional is written as an empty field.
        context.setField("", named: key.stringValue)
    }

    mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        try FieldEncoder(context: context, key: key).encode(value)
    }

    // The default implementations of `encodeIfPresent` skip a nil value, and
    // its column would then be missing from the header.

    private mutating func encodeOptional<T: Encodable>(_ value: T?, _ key: Key) throws {
        if let value {
            try encode(value, forKey: key)
        } else {
            try encodeNil(forKey: key)
        }
    }

    mutating func encodeIfPresent<T: Encodable>(_ value: T?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: Bool?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: String?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: Double?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: Float?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: Int?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: Int8?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: Int16?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: Int32?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: Int64?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: UInt?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: UInt8?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: UInt16?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: UInt32?, forKey key: Key) throws { try encodeOptional(value, key) }
    mutating func encodeIfPresent(_ value: UInt64?, forKey key: Key) throws { try encodeOptional(value, key) }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy type: NestedKey.Type, forKey key: Key
    ) -> KeyedEncodingContainer<NestedKey> {
        FieldEncoder(context: context, key: key).container(keyedBy: type)
    }

    mutating func nestedUnkeyedContainer(forKey key: Key) -> UnkeyedEncodingContainer {
        FieldEncoder(context: context, key: key).unkeyedContainer()
    }

    mutating func superEncoder() -> Encoder {
        context.fail("CSV rows have no super type")
        return RowEncoder(context: context)
    }

    mutating func superEncoder(forKey key: Key) -> Encoder {
        FieldEncoder(context: context, key: key)
    }
}
