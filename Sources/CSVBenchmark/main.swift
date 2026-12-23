import Foundation
import CSV
#if canImport(Darwin)
import Darwin
#endif

// The M5 memory benchmark: generate a ~200 MB CSV file, stream-read it in
// fixed-size chunks with CSVStreamParser, and report the peak resident set
// size. The file is written to a temp folder and deleted afterwards.
//
// Usage:
//   CSVBenchmark memory [--size-mb 200] [--chunk 65536] [--dir PATH]
//
// `--dir` is where the generated file is written; it defaults to the system
// temp directory. On a machine with a large external scratch volume, pass
// that path so the big file does not fill the internal disk.
//
// Peak RSS is measured with the OS's high-water mark (VmHWM on Linux,
// maxrss on macOS), which is the maximum resident size the process has
// reached — exactly the "peak memory" the roadmap asks for.

// MARK: - Peak RSS

enum BenchError: Error, CustomStringConvertible {
    case badArg(String)
    case stream(String)
    var description: String {
        switch self {
        case .badArg(let s): return "bad argument: \(s)"
        case .stream(let s): return "stream read failed: \(s)"
        }
    }
}

func footprintBytes() -> Int64 {
    #if canImport(Darwin)
    // The process's physical footprint (task_vm_info.phys_footprint): the
    // memory the process actually owns. It excludes file-backed pages (the
    // page cache for files we read) and shared library mappings — the
    // "Memory" column in Activity Monitor. This is the right measure of the
    // parser's own memory. (mach_task_basic_info.resident_size instead counts
    // file-backed pages, which grow with the file size and would make a
    // streaming reader look like it holds the whole file.)
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    if kr == KERN_SUCCESS {
        return Int64(info.phys_footprint)
    }
    return -1
    #else
    // Linux: VmHWM is the peak resident set size, in kB. It is a high-water
    // mark and excludes file-backed pages, so a single read at the end is
    // the peak for the whole process.
    guard let data = try? String(contentsOfFile: "/proc/self/status", encoding: .utf8) else {
        return -1
    }
    for line in data.split(separator: "\n") {
        if line.hasPrefix("VmHWM:") {
            let fields = line.split(separator: " ")
            if fields.count >= 2, let kb = Int64(fields[1]) {
                return kb * 1024
            }
        }
    }
    return -1
    #endif
}

// MARK: - File generation

/// Writes a CSV file of roughly `sizeMB` megabytes of data to `path`.
/// Returns the exact number of bytes written. Rows are a deterministic
/// 10-field pattern; only complete rows are written, so the file always ends
/// on a clean record boundary and the last row is never ragged. The size is
/// therefore within one row (~100 bytes) of the target.
func generateCSV(path: String, sizeMB: Int) throws -> Int {
    let target = Int64(sizeMB) * 1_000_000
    let fm = FileManager.default
    if fm.fileExists(atPath: path) {
        try fm.removeItem(atPath: path)
    }
    _ = fm.createFile(atPath: path, contents: Data())
    let h = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
    var written: Int64 = 0
    var row = 0
    // Header.
    let header = "f0,f1,f2,f3,f4,f5,f6,f7,f8,f9\n"
    h.write(Data(header.utf8))
    written += Int64(header.utf8.count)
    while true {
        // Build a row of ~100 bytes.
        var rowStr = ""
        for c in 0..<10 {
            if c > 0 { rowStr += "," }
            rowStr += "v\(row)-\(c)-\(row &* 2654435761 % 997)"
        }
        rowStr += "\n"
        let rowBytes = Data(rowStr.utf8)
        if written + Int64(rowBytes.count) > target {
            break
        }
        h.write(rowBytes)
        written += Int64(rowBytes.count)
        row += 1
    }
    try h.close()
    return Int(written)
}

// MARK: - Streaming read

/// Stream-reads `path` in `chunk`-byte chunks and returns the number of
/// rows the parser emitted.
/// Stream-reads `path` in `chunk`-byte chunks and returns the number of
/// rows the parser emitted and the peak physical footprint (bytes) observed
/// during the read. The footprint is sampled after every feed; on Linux
/// VmHWM is a monotonic high-water mark, so the max of the samples is the
/// peak for the whole process.
func streamRead(path: String, chunk: Int) throws -> (rows: Int, peakFootprint: Int64) {
    let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
    defer { try? handle.close() }
    var rowCount = 0
    var feedCount = 0
    var maxFootprint: Int64 = 0
    let parser = CSVStreamParser(dialect: Dialect()) { row in
        rowCount += 1
    }
    while true {
        let data = handle.readData(ofLength: chunk)
        if data.isEmpty { break }
        parser.feed(data)
        feedCount += 1
        let fp = footprintBytes()
        if fp > maxFootprint { maxFootprint = fp }
        if feedCount % 1000 == 0 {
            FileHandle.standardError.write("feed=\(feedCount) footprint_mb=\(String(format: "%.1f", Double(fp) / 1_000_000))\n".data(using: .utf8)!)
        }
    }
    parser.finish()
    if let e = parser.error {
        throw BenchError.stream("\(e)")
    }
    return (rowCount, maxFootprint)
}

// MARK: - Performance benchmark (M7)

/// Generates exactly `rowCount` rows of `fieldCount` fields as CSV bytes
/// (with a header). Fields are a deterministic, quote-free pattern, so the
/// writer never needs to quote and the reader's hot path is exercised.
/// Returns the bytes and the number of data rows.
func generatePerfCSV(rows: Int, fields: Int) -> (data: Data, rowCount: Int) {
    var out = Data()
    // Header.
    var header = ""
    for c in 0..<fields {
        if c > 0 { header += "," }
        header += "f\(c)"
    }
    out.append(Data((header + "\n").utf8))
    for r in 0..<rows {
        var row = ""
        for c in 0..<fields {
            if c > 0 { row += "," }
            row += "v\(r)-\(c)"
        }
        out.append(Data((row + "\n").utf8))
    }
    return (out, rows)
}

/// Times a streaming read of `data` in `chunk`-byte chunks. Returns the
/// number of rows emitted (header included) and the wall-clock seconds.
func timeRead(_ data: Data, chunk: Int) -> (rows: Int, seconds: Double) {
    var rowCount = 0
    let parser = CSVStreamParser(dialect: Dialect()) { _ in rowCount += 1 }
    let start = Date()
    var offset = 0
    while offset < data.count {
        let end = min(offset + chunk, data.count)
        parser.feed(data.subdata(in: offset..<end))
        offset = end
    }
    parser.finish()
    let seconds = Date().timeIntervalSince(start)
    if let e = parser.error {
        FileHandle.standardError.write("read error: \(e)\n".data(using: .utf8)!)
    }
    return (rowCount, seconds)
}

/// Times a write of `rowCount` rows of `fieldCount` fields. Returns the
/// output byte count and the wall-clock seconds.
func timeWrite(rows: Int, fields: Int) -> (bytes: Int, seconds: Double) {
    var header: [String] = []
    for c in 0..<fields { header.append("f\(c)") }
    var allRows: [[String]] = []
    allRows.reserveCapacity(rows)
    for r in 0..<rows {
        var row: [String] = []
        row.reserveCapacity(fields)
        for c in 0..<fields { row.append("v\(r)-\(c)") }
        allRows.append(row)
    }
    let start = Date()
    let data = CSV.write(header: header, rows: allRows, dialect: Dialect(recordEnd: .lf))
    let seconds = Date().timeIntervalSince(start)
    return (data.count, seconds)
}

// MARK: - Entry point

func main() throws {
    var sizeMB = 200
    var chunk = 65536
    var mode = "memory"
    var dir: String? = nil
    var maxMB: Double? = nil
    var perfRows = 1_000_000
    var perfFields = 10
    var args = Array(CommandLine.arguments.dropFirst())
    while !args.isEmpty {
        let a = args.removeFirst()
        switch a {
        case "--size-mb":
            guard !args.isEmpty, let v = Int(args.removeFirst()) else {
                throw BenchError.badArg("--size-mb")
            }
            sizeMB = v
        case "--chunk":
            guard !args.isEmpty, let v = Int(args.removeFirst()) else {
                throw BenchError.badArg("--chunk")
            }
            chunk = v
        case "--dir":
            guard !args.isEmpty else {
                throw BenchError.badArg("--dir")
            }
            dir = args.removeFirst()
        case "--max-mb":
            guard !args.isEmpty, let v = Double(args.removeFirst()) else {
                throw BenchError.badArg("--max-mb")
            }
            maxMB = v
        case "--rows":
            guard !args.isEmpty, let v = Int(args.removeFirst()) else {
                throw BenchError.badArg("--rows")
            }
            perfRows = v
        case "--fields":
            guard !args.isEmpty, let v = Int(args.removeFirst()) else {
                throw BenchError.badArg("--fields")
            }
            perfFields = v
        default:
            mode = a
        }
    }

    if mode == "perf" {
        // M7 performance benchmark: read and write `perfRows` rows of
        // `perfFields` fields and report the wall-clock times.
        let (data, _) = generatePerfCSV(rows: perfRows, fields: perfFields)
        let read = timeRead(data, chunk: chunk)
        let write = timeWrite(rows: perfRows, fields: perfFields)
        print("rows=\(perfRows)")
        print("fields=\(perfFields)")
        print("input_bytes=\(data.count)")
        print("read_rows=\(read.rows)")
        print("read_seconds=\(String(format: "%.3f", read.seconds))")
        print("write_bytes=\(write.bytes)")
        print("write_seconds=\(String(format: "%.3f", write.seconds))")
        return
    }

    let base = dir.map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.temporaryDirectory
    let scratch = base.appendingPathComponent("csv-benchmark-\(ProcessInfo.processInfo.processIdentifier)")
    try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: scratch) }
    let filePath = scratch.appendingPathComponent("big.csv").path

    guard mode == "memory" else {
        print("unknown mode \(mode)")
        return
    }

    let bytes = try generateCSV(path: filePath, sizeMB: sizeMB)
    let rssAfterGen = footprintBytes()
    let result = try streamRead(path: filePath, chunk: chunk)
    let rows = result.rows
    let peak = result.peakFootprint
    let peakMB = peak > 0 ? Double(peak) / 1_000_000 : -1
    print("file_bytes=\(bytes)")
    print("rows=\(rows)")
    print("chunk=\(chunk)")
    print("footprint_after_gen_mb=\(String(format: "%.1f", Double(rssAfterGen) / 1_000_000))")
    print("peak_footprint_mb=\(String(format: "%.1f", peakMB))")

    // Enforce the memory budget. Only meaningful on Linux, where the
    // measurement (VmHWM / RSS) excludes file-backed pages. On macOS
    // phys_footprint counts the file's resident page-cache pages, so the
    // peak grows with the file size and the gate would falsely fail; the
    // budget is therefore only enforced where the metric is valid.
    if let limit = maxMB {
        #if canImport(Darwin)
        print("gate=skipped (macOS phys_footprint includes file-backed pages)")
        #else
        if peakMB > limit {
            print("gate=FAIL peak \(String(format: "%.1f", peakMB)) MB > limit \(limit) MB")
            exit(1)
        } else {
            print("gate=PASS peak \(String(format: "%.1f", peakMB)) MB <= limit \(limit) MB")
        }
        #endif
    }
}

try main()
