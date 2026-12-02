import Foundation

/// Convenience entry points that read a whole source in chunks and drive a
/// `CSVStreamParser` for you. Each one calls `onRow` once per completed row
/// (in order, including the header row) and throws the first error the
/// parser records. Memory stays flat: only the current row is held at a
/// time, regardless of the size of the source.
extension CSVStreamParser {
    /// Reads the file at `url` in `chunkSize`-byte chunks.
    ///
    /// The file is read with a `FileHandle`, so it need not fit in memory.
    /// `onRow` is called once per completed row, in order.
    public static func read(
        url: URL,
        dialect: Dialect = Dialect(),
        chunkSize: Int = 65_536,
        onRow: @escaping ([String]) -> Void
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
        onRow: @escaping ([String]) -> Void
    ) throws {
        let parser = CSVStreamParser(dialect: dialect, onRow: onRow)
        while parser.error == nil {
            let data = fileHandle.readData(ofLength: chunkSize)
            if data.isEmpty { break }
            parser.feed(data)
        }
        parser.finish()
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
        onRow: @escaping ([String]) -> Void
    ) async throws where S.Element == Data {
        let parser = CSVStreamParser(dialect: dialect, onRow: onRow)
        do {
            for try await chunk in sequence {
                parser.feed(chunk)
                if parser.error != nil { break }
            }
        }
        // If the sequence itself threw, let that error propagate: the input
        // was cut off and the parse is incomplete.
        if parser.error == nil {
            parser.finish()
            if let e = parser.error { throw e }
        }
    }
}
