import Foundation

/// Poison containers returned by the non-throwing container methods of the row
/// encoder. A flat CSV row never requests these; a nested type is rejected by
/// the throwing generic `encode<T>` before it can reach them. If one is ever
/// reached, its encode methods throw a clear error instead of silently
/// dropping data.

/// A keyed container whose every encode throws.
struct PoisonKeyed<Key: CodingKey>: KeyedEncodingContainerProtocol {
    var codingPath: [CodingKey] { [] }

    private func fail() throws -> Never {
        throw CSVError(kind: .notFlat, message: "CSV rows are flat; nested containers are not supported")
    }

    mutating func encode(_ value: Bool, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: String, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: Double, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: Float, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: Int, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: Int8, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: Int16, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: Int32, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: Int64, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: UInt, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: UInt8, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: UInt16, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: UInt32, forKey key: Key) throws { try fail() }
    mutating func encode(_ value: UInt64, forKey key: Key) throws { try fail() }
    mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws { try fail() }
    mutating func encodeNil(forKey key: Key) throws { try fail() }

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

/// An unkeyed container whose every append throws.
struct PoisonUnkeyed: UnkeyedEncodingContainer {
    var codingPath: [CodingKey] { [] }
    var count: Int { 0 }
    var isNested: Bool { true }

    private func fail() throws -> Never {
        throw CSVError(kind: .notFlat, message: "CSV rows are flat; unkeyed containers are not supported")
    }

    mutating func append(_ value: Bool) throws { try fail() }
    mutating func append(_ value: String) throws { try fail() }
    mutating func append(_ value: Double) throws { try fail() }
    mutating func append(_ value: Float) throws { try fail() }
    mutating func append(_ value: Int) throws { try fail() }
    mutating func append(_ value: Int8) throws { try fail() }
    mutating func append(_ value: Int16) throws { try fail() }
    mutating func append(_ value: Int32) throws { try fail() }
    mutating func append(_ value: Int64) throws { try fail() }
    mutating func append(_ value: UInt) throws { try fail() }
    mutating func append(_ value: UInt8) throws { try fail() }
    mutating func append(_ value: UInt16) throws { try fail() }
    mutating func append(_ value: UInt32) throws { try fail() }
    mutating func append(_ value: UInt64) throws { try fail() }
    mutating func append<T: Encodable>(_ value: T) throws { try fail() }
    mutating func encodeNil() throws { try fail() }
    mutating func encode(_ value: Bool) throws { try fail() }
    mutating func encode(_ value: String) throws { try fail() }
    mutating func encode(_ value: Double) throws { try fail() }
    mutating func encode(_ value: Float) throws { try fail() }
    mutating func encode(_ value: Int) throws { try fail() }
    mutating func encode(_ value: Int8) throws { try fail() }
    mutating func encode(_ value: Int16) throws { try fail() }
    mutating func encode(_ value: Int32) throws { try fail() }
    mutating func encode(_ value: Int64) throws { try fail() }
    mutating func encode(_ value: UInt) throws { try fail() }
    mutating func encode(_ value: UInt8) throws { try fail() }
    mutating func encode(_ value: UInt16) throws { try fail() }
    mutating func encode(_ value: UInt32) throws { try fail() }
    mutating func encode(_ value: UInt64) throws { try fail() }
    mutating func encode<T: Encodable>(_ value: T) throws { try fail() }
    // Int128 and UInt128 exist only from the Swift 6.0 standard library.
    #if compiler(>=6.0)
    @available(macOS 15.0, iOS 18.0, watchOS 11.0, tvOS 18.0, visionOS 2.0, *)
    mutating func encode(_ value: Int128) throws { try fail() }
    @available(macOS 15.0, iOS 18.0, watchOS 11.0, tvOS 18.0, visionOS 2.0, *)
    mutating func encode(_ value: UInt128) throws { try fail() }
    #endif

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
        KeyedEncodingContainer(PoisonKeyed<NestedKey>())
    }
    mutating func nestedUnkeyedContainer() -> UnkeyedEncodingContainer {
        PoisonUnkeyed()
    }
    func superEncoder() -> Encoder {
        PoisonEncoder()
    }
}

/// A single-value container whose every encode throws.
struct PoisonSingle: SingleValueEncodingContainer {
    var codingPath: [CodingKey] { [] }

    private func fail() throws -> Never {
        throw CSVError(kind: .notFlat, message: "CSV rows are keyed; single-value containers are not supported")
    }

    func encode(_ value: Bool) throws { try fail() }
    func encode(_ value: String) throws { try fail() }
    func encode(_ value: Double) throws { try fail() }
    func encode(_ value: Float) throws { try fail() }
    func encode(_ value: Int) throws { try fail() }
    func encode(_ value: Int8) throws { try fail() }
    func encode(_ value: Int16) throws { try fail() }
    func encode(_ value: Int32) throws { try fail() }
    func encode(_ value: Int64) throws { try fail() }
    func encode(_ value: UInt) throws { try fail() }
    func encode(_ value: UInt8) throws { try fail() }
    func encode(_ value: UInt16) throws { try fail() }
    func encode(_ value: UInt32) throws { try fail() }
    func encode(_ value: UInt64) throws { try fail() }
    func encode<T: Encodable>(_ value: T) throws { try fail() }
    func encodeNil() throws { try fail() }
}

/// An encoder whose containers are all poison.
final class PoisonEncoder: Encoder {
    var codingPath: [CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        KeyedEncodingContainer(PoisonKeyed<Key>())
    }
    func unkeyedContainer() -> UnkeyedEncodingContainer {
        PoisonUnkeyed()
    }
    func singleValueContainer() -> SingleValueEncodingContainer {
        PoisonSingle()
    }
}
