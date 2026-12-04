import Foundation

/// Convenience entry points that read a whole source in chunks and drive a
/// `CSVStreamParser` for you. Each one calls `onRow` once per completed row
/// (in order, including the header row) and throws the first error the
/// parser records. Memory is bounded by the longest row (see
/// `Dialect.maxRowLength`), not by the size of the source.
///
/// `onRow` may throw: the first error it throws stops the read at once and
/// is rethrown to the caller, so a caller can abort early.
extension CSVStreamParser {
    /// Reads the file at `url` in `chunkSize`-byte chunks.
    ///
    /// The file is read with a `FileHandle`, so it need not fit in memory.
    /// `onRow` is called once per completed row, in order.
    public static func read(
        url: URL,
        dialect: Dialect = Dialect(),
        chunkSize: Int = 65_536,
        onRow: @escaping ([String]) throws -> Void
    ) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try read(fileHandle: handle, dialect: dialect, chunkSize: chunkSize, onRow: onRow)
    }

    /// Reads from an already-open `FileHandle` in `chunkSize`-byte chunks.
    ///
    /// The caller keeps ownership of the handle and is responsible for
    /// closing it. Reading stops at end of file or at the first parse error.
    public static func read(
        fileHandle: FileHandle,
        dialect: Dialect = Dialect(),
        chunkSize: Int = 65_536,
        onRow: @escaping ([String]) throws -> Void
    ) throws {
        let sink = RowSink(onRow)
        let parser = CSVStreamParser(dialect: dialect, onRow: sink.deliver)
        while parser.error == nil, sink.failure == nil {
            // `read(upToCount:)` throws on an I/O error; `readData` would
            // raise an Objective-C exception on Darwin.
            guard let data = try fileHandle.read(upToCount: max(1, chunkSize)), !data.isEmpty else { break }
            parser.feed(data)
        }
        try sink.rethrow()
        parser.finish()
        try sink.rethrow()
        if let e = parser.error { throw e }
    }

    /// Reads from an `AsyncSequence` of `Data` chunks (for example, a
    /// network stream that yields bytes as they arrive).
    ///
    /// Each element is fed to the parser as one chunk; the size of each
    /// chunk is irrelevant to correctness. `onRow` is called once per
    /// completed row, in order. If the sequence ends, the parser is
    /// finished and any pending error is thrown.
    public static func read<S: AsyncSequence>(
        from sequence: S,
        dialect: Dialect = Dialect(),
        onRow: @escaping ([String]) throws -> Void
    ) async throws where S.Element == Data {
        let sink = RowSink(onRow)
        let parser = CSVStreamParser(dialect: dialect, onRow: sink.deliver)
        do {
            for try await chunk in sequence {
                parser.feed(chunk)
                if parser.error != nil || sink.failure != nil { break }
            }
        }
        // If the sequence itself threw, let that error propagate: the input
        // was cut off and the parse is incomplete.
        try sink.rethrow()
        if parser.error == nil {
            parser.finish()
            try sink.rethrow()
            if let e = parser.error { throw e }
        } else if let e = parser.error {
            throw e
        }
    }
}

/// Adapts a throwing row callback to the parser's non-throwing one: it
/// remembers the first error and drops every later row.
private final class RowSink {
    private let body: ([String]) throws -> Void
    private(set) var failure: Error?

    init(_ body: @escaping ([String]) throws -> Void) { self.body = body }

    func deliver(_ row: [String]) {
        guard failure == nil else { return }
        do { try body(row) } catch { failure = error }
    }

    func rethrow() throws {
        if let failure { throw failure }
    }
}
