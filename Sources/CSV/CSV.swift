import Foundation

/// The `CSV` library entry point.
public enum CSV {
    /// Parses `data` (UTF-8) as CSV with the given dialect and returns the
    /// rows as arrays of fields, including the header row.
    ///
    /// M0: not implemented yet; throws `CSVError(kind: .notImplemented)`.
    public static func parse(
        _ data: Data,
        dialect: Dialect = Dialect()
    ) throws -> [[String]] {
        throw CSVError(kind: .notImplemented)
    }
}
