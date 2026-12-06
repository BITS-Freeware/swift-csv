# Changelog

All notable changes to this project are recorded here. The format is based
on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- `Dialect.maxRowLength` (default 4,194,304 scalars; `nil` for none): the
  streaming reader stops with the new `CSVError.Kind.limitExceeded` instead
  of buffering an unbounded row. The limit is checked after every scalar
  (the record end does not count), so the result does not depend on chunk
  sizes, and `feed` parses a large chunk 64 KB at a time. Adding an error kind can affect callers
  that switch over `CSVError.Kind` without a `default`.
- `CSVEncoder(sanitizeFormulas:)`, off by default, defuses spreadsheet
  formula injection; the risk is documented in the README. Only plain
  decimal numbers are exempt (`-inf`, `-nan` and hex floats are prefixed).
- `Sendable` conformance for `Dialect`, `CSVError`, `CSVWarning`, `Row`,
  `CSV.Table`, `CSV.ParseResult`, `CSVDecoder` and `CSVEncoder` and their
  nested option types.

### Changed

- The `onRow` closure of `CSVStreamParser.read(url:)`, `read(fileHandle:)`
  and `read(from:)` may now throw; the error stops the read and is rethrown.
  Existing non-throwing closures keep compiling.
- File reads use `FileHandle.read(upToCount:)`, so an I/O error is thrown
  instead of raising an Objective-C exception on Darwin.

### Fixed

- The writer now quotes a field that starts with U+FEFF and, for trimming
  dialects, fields with leading or trailing space or tab, so
  `read(write(table)) == table` holds for those tables.
- `CSVDecoder.decode(_:from: Data)` throws `invalidUTF8` instead of
  replacing bad bytes with U+FFFD (behavior change: input that used to
  decode now throws).
- `CSVStreamParser.read(from:)` (async) now throws a parse error that stopped
  the read early; it was dropped before.
- README: streaming memory is bounded by the longest row, not constant;
  Swift 5.10 or later is required.
- Both readers and `CSVDecoder` reject all ill-formed UTF-8 (overlong
  forms, surrogates, values above U+10FFFF, bad or stray continuation
  bytes, a sequence cut off at the end). The streaming reader used to
  decode some of these as Latin-1 text and drop a truncated sequence; the
  batch reader dropped surrogates (behavior change: such input now throws).
- Streaming error and warning byte offsets were relative to the current
  chunk; they are now absolute and match the batch reader at every chunk
  size. An error at end of input is reported at the input's byte length,
  not inside its last multi-byte character.
- `CSVDecoder` no longer traps on hostile values: an out-of-range `Int8`
  through `UInt32` field throws `invalidField`, a field missing from a
  short lenient row decodes as `nil` (or throws `raggedRow` when
  required), and a `Decimal` field must be a whole decimal literal
  (`12abc` used to decode as 12).
- `CSVEncoder` throws `invalidField` for a date that `.unixTimestamp`
  cannot write (non-finite or out of `Int64` range) instead of trapping.
- New date strategy `.secondsSince1970` reads and writes Unix time.
  `.unixTimestamp` keeps counting from the 2001 reference date, as in
  0.1.0, so files written with it still read back correctly; its docs now
  say so. (A new case on the public `DateStrategy` enums: an exhaustive
  `switch` over them needs a new branch.)
- A dialect whose delimiter or quote is U+FEFF is rejected as invalid,
  since its output would be read back as a byte order mark.
- Docs: strict mode can still record the byte order mark warning that
  `.stripWithWarning` asks for.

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
