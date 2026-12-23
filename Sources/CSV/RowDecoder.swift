import Foundation

/// What every row of one `decode` call shares.
final class DecodingContext {
    let header: [String]
    /// The first column with each name.
    let columns: [String: Int]
    let bool: CSVDecoder.BoolStrategy
    let dates: DateText
    let userInfo: [CodingUserInfoKey: Any]

    init(header: [String], bool: CSVDecoder.BoolStrategy, dates: DateText, userInfo: [CodingUserInfoKey: Any]) {
        self.header = header
        self.columns = Dictionary(zip(header, header.indices), uniquingKeysWith: { first, _ in first })
        self.bool = bool
        self.dates = dates
        self.userInfo = userInfo
    }
}

/// The `Decoder` handed to a row type's `init(from:)`. It exposes the row's
/// fields as a keyed container whose keys are the header names, so a flat
/// `Codable` type is decoded column by column.
struct RowDecoder: Decoder, SingleValueDecodingContainer {
    let context: DecodingContext
    let fields: [String]
    /// The line that the row starts on.
    let line: Int

    var codingPath: [CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { context.userInfo }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        KeyedDecodingContainer(RowKeyedContainer<Key>(row: self))
    }

    func unkeyedContainer() throws -> UnkeyedDecodingContainer {
        throw notFlat("a row is keyed by header name, not a list")
    }

    // A type that wraps the row type decodes itself from the whole row.
    func singleValueContainer() throws -> SingleValueDecodingContainer { self }
    func decodeNil() -> Bool { false }

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        if FieldDecoder.isScalar(type) {
            throw notFlat("a row is keyed by header name, not a single \(type)")
        }
        return try T(from: self)
    }

    func notFlat(_ message: String) -> CSVError {
        CSVError(kind: .notFlat, line: line, message: "row at line \(line): \(message)")
    }
}

/// The keyed container for one row. Keys are matched to columns by their
/// string value (the header name).
struct RowKeyedContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
    let row: RowDecoder

    var codingPath: [CodingKey] { [] }

    /// The columns that this row has a field for.
    var allKeys: [Key] {
        row.context.header.indices
            .filter { $0 < row.fields.count && row.context.columns[row.context.header[$0]] == $0 }
            .compactMap { Key(stringValue: row.context.header[$0]) }
    }

    func contains(_ key: Key) -> Bool {
        row.context.columns[key.stringValue] != nil
    }

    func decodeNil(forKey key: Key) throws -> Bool {
        // A missing column, or a field missing from a short (lenient) row.
        guard let column = row.context.columns[key.stringValue], column < row.fields.count else { return true }
        return row.fields[column].isEmpty
    }

    private func field(_ key: Key) throws -> FieldDecoder {
        let line = row.line
        guard let column = row.context.columns[key.stringValue] else {
            throw CSVError(
                kind: .missingColumn, line: line,
                message: "row at line \(line): no column named \(key.stringValue)")
        }
        guard column < row.fields.count else {
            // Only a lenient reader lets a short row through.
            throw CSVError(
                kind: .raggedRow, line: line,
                message: "row at line \(line): no field for column \(key.stringValue)")
        }
        return FieldDecoder(text: row.fields[column], key: key, line: line, context: row.context)
    }

    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        try field(key).decode(type)
    }

    // A field holds one value: only a type that decodes itself from a single
    // value can come from it.

    func nestedContainer<NestedKey: CodingKey>(
        keyedBy type: NestedKey.Type, forKey key: Key
    ) throws -> KeyedDecodingContainer<NestedKey> {
        throw row.notFlat("\(key.stringValue) is nested; nested types are not supported")
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> UnkeyedDecodingContainer {
        throw row.notFlat("\(key.stringValue) is nested; nested types are not supported")
    }

    func superDecoder() throws -> Decoder {
        throw row.notFlat("CSV rows have no super type")
    }

    func superDecoder(forKey key: Key) throws -> Decoder { try field(key) }
}
