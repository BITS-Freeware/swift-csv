import Foundation

/// Decodes one field. Types that decode themselves from a single value (an
/// enum with raw values, a `UUID`, or a wrapper around a scalar) get this
/// decoder; types that ask for a keyed or an unkeyed container are not flat.
struct FieldDecoder: Decoder, SingleValueDecodingContainer {
    let text: String
    let key: CodingKey
    let line: Int
    let context: DecodingContext

    var codingPath: [CodingKey] { [key] }
    var userInfo: [CodingUserInfoKey: Any] { context.userInfo }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        throw notFlat()
    }
    func unkeyedContainer() throws -> UnkeyedDecodingContainer { throw notFlat() }
    func singleValueContainer() throws -> SingleValueDecodingContainer { self }

    func decodeNil() -> Bool { text.isEmpty }

    static func isScalar(_ type: Any.Type) -> Bool {
        switch type {
        case is Bool.Type, is String.Type, is Double.Type, is Float.Type,
             is Decimal.Type, is Date.Type, is URL.Type,
             is Int.Type, is Int8.Type, is Int16.Type, is Int32.Type, is Int64.Type,
             is UInt.Type, is UInt8.Type, is UInt16.Type, is UInt32.Type, is UInt64.Type:
            return true
        default:
            return false
        }
    }

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        // The scalar types' own `init(from:)` would call back into here.
        let value: Any?
        switch type {
        case is String.Type: value = text
        case is Bool.Type: value = bool()
        case is Double.Type: value = number(Double(text))
        case is Float.Type: value = number(Float(text))
        case is Decimal.Type: value = decimal()
        case is Date.Type: value = context.dates.date(from: text)
        case is URL.Type: value = text.isEmpty ? nil : URL(string: text)
        case is Int.Type: value = Int(text)
        case is Int8.Type: value = Int8(text)
        case is Int16.Type: value = Int16(text)
        case is Int32.Type: value = Int32(text)
        case is Int64.Type: value = Int64(text)
        case is UInt.Type: value = UInt(text)
        case is UInt8.Type: value = UInt8(text)
        case is UInt16.Type: value = UInt16(text)
        case is UInt32.Type: value = UInt32(text)
        case is UInt64.Type: value = UInt64(text)
        default: return try T(from: self)
        }
        guard let value = value as? T else {
            throw CSVError(
                kind: .invalidField, line: line,
                message: "row at line \(line): \(key.stringValue) is not a valid \(type) (got \(text))")
        }
        return value
    }

    private func bool() -> Bool? {
        if text == context.bool.trueString { return true }
        if text == context.bool.falseString { return false }
        return nil
    }

    /// `Double("1e999")` is infinite. That is not the number in the field, so
    /// only a spelled-out infinity is one.
    private func number<T: BinaryFloatingPoint>(_ value: T?) -> T? {
        guard let value, value.isInfinite else { return value }
        return text.utf8.contains { (0x30...0x39).contains($0) } ? nil : value
    }

    private func decimal() -> Decimal? {
        // `Decimal(string:)` accepts a valid prefix ("12abc" gives 12), so
        // check the whole field first.
        guard CSVEncoder.isPlainNumber(text),
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")),
              !value.isNaN else { return nil }
        return value
    }

    private func notFlat() -> CSVError {
        CSVError(
            kind: .notFlat, line: line,
            message: "row at line \(line): \(key.stringValue) is not a flat type (nested types are not supported)")
    }
}
