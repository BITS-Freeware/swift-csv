# Changelog

All notable changes to this project are recorded here. The format is based
on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
adheres to [Semantic Versioning](https://semver.org/).

## [0.1.0] - 2026-12-02

First release.

### Added

- A strict CSV reader over `String` and `Data` (UTF-8) that follows RFC 4180
  (plus LF record ends) and reports every deviation as an error carrying
  line, column and byte offset.
- A round-trip writer that quotes only when needed (or always, by option),
  doubles quotes, and writes the dialect's record end after every row.
  `read(write(table)) == table` for any table.
- `CSV.Dialect`: delimiter, quote, record end, byte order mark handling,
  whitespace trimming, and a lenient mode that accepts the common
  malformations and reports each as a warning instead of an error.
- Header handling (first row, supplied, or none) with duplicate and empty
  header names reported, and `CSV.Row` with lookup by index and by name.
- Streaming reads from a `FileHandle`, a `URL`, or an `AsyncSequence` of
  bytes in chunks, with a quoted field or a multi-byte character split
  across chunk boundaries handled correctly. Memory stays flat on large
  input.
- `CSVDecoder` and `CSVEncoder` for flat `Codable` types: columns by header
  name or `CodingKeys`, optionals as empty fields, numbers, `Bool`
  (configurable spellings), `Date` (configurable strategy), `Decimal`, and
  nested types rejected with a clear error.
- A throughput benchmark (`CSVBenchmark perf`) and a quick mode in
  `scripts/check.sh`.

### Conformance

- Passes the vendored `csv-spectrum` suite.
- Every RFC 4180 section 2 rule has a passing and a failing test.
- Round trips: for 1,000 seeded random tables in every dialect,
  `read(write(table)) == table`.

[0.1.0]: https://github.com/BITS-Freeware/swift-csv/releases/tag/v0.1.0
