import Foundation

/// Encodes one field. Types that encode themselves as a single value (an enum
/// with raw values, a `UUID`, or a wrapper around a scalar) get this encoder;
/// types that ask for a keyed or an unkeyed container are not flat.
struct FieldEncoder: Encoder, SingleValueEncodingContainer {
    let context: EncodingContext
    let key: CodingKey

    var codingPath: [CodingKey] { [key] }
    var userInfo: [CodingUserInfoKey: Any] { context.userInfo }

    private func failNotFlat() {
        context.fail("\(key.stringValue) is not a flat type (nested types are not supported)")
    }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        failNotFlat()
        return KeyedEncodingContainer(RowKeyedEncodingContainer<Key>(context: context))
    }

    func unkeyedContainer() -> UnkeyedEncodingContainer {
        failNotFlat()
        return RefusingUnkeyedContainer(context: context)
    }

    func singleValueContainer() -> SingleValueEncodingContainer { self }

    func encodeNil() throws { context.setField("", named: key.stringValue) }

    func encode<T: Encodable>(_ value: T) throws {
        if let text = try text(of: value) {
            context.setField(text, named: key.stringValue)
        } else {
            try value.encode(to: self)
            if let failure = context.failure { throw failure }
        }
    }

    /// The text of a scalar, or `nil` for any other type.
    private func text(of value: some Encodable) throws -> String? {
        switch value {
        case let value as String: return value
        case let value as Bool: return value ? context.bool.trueString : context.bool.falseString
        case let value as Decimal: return value.description
        case let value as URL: return value.absoluteString
        case let value as Date:
            guard let text = context.dates.text(from: value) else {
                throw CSVError(
                    kind: .invalidField,
                    message: "\(key.stringValue): the date strategy can't write \(value.timeIntervalSince1970)")
            }
            return text
        default:
            return FieldDecoder.isScalar(type(of: value)) ? String(describing: value) : nil
        }
    }
}

/// Stands in for a list that a flat row can't hold. Asking for it has already
/// recorded the failure, so nothing written to it is ever used.
struct RefusingUnkeyedContainer: UnkeyedEncodingContainer {
    let context: EncodingContext
    var codingPath: [CodingKey] { [] }
    var count: Int { 0 }

    private func refuse() throws {
        throw context.failure ?? CSVError(kind: .notFlat)
    }

    mutating func encodeNil() throws { try refuse() }
    mutating func encode<T: Encodable>(_ value: T) throws { try refuse() }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy type: NestedKey.Type
    ) -> KeyedEncodingContainer<NestedKey> {
        KeyedEncodingContainer(RowKeyedEncodingContainer<NestedKey>(context: context))
    }

    mutating func nestedUnkeyedContainer() -> UnkeyedEncodingContainer { self }
    mutating func superEncoder() -> Encoder { RowEncoder(context: context) }
}
