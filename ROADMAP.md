# Roadmap

Goal: `swift-csv` 0.1.0, a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, Linux) that reads and writes CSV exactly as RFC 4180 describes it, handles the dialects people actually send (other delimiters, CRLF or LF, a byte order mark, ragged rows), streams large files in constant memory, and maps rows to and from `Codable` types.

Fixed choices: Swift Package Manager only; one library product, `CSV`; no dependencies outside the Swift standard library and Foundation; MIT license; `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories). Strict mode is the default: it follows RFC 4180 and reports every deviation as an error with line, column and byte offset. Lenient mode is opt-in and documented case by case.

Oracles:
- The `csv-spectrum` suite (github.com/max-mapper/csv-spectrum: each `csvs/*.csv` with its expected `json/*.json`), vendored under `Tests/Conformance/csv-spectrum/` with a `SOURCE.md` naming the upstream commit and license.
- Every rule and example in RFC 4180 section 2, written into tests with the rule number in each test name.
- Round trips: for seeded random tables, `read(write(table)) == table` in every dialect.

## M0: Skeleton and CI
Package `CSV`, `scripts/check.sh` (swift build, swift test), `.github/workflows/ci.yml` on `ubuntu-latest` and `macos-latest`, and the vendored suite with its `SOURCE.md`. A test harness that loads each suite case and runs it (cases expected to fail for now are listed, not skipped silently).
Done when: `scripts/check.sh` passes locally and on CI.

## M1: Strict reader
A reader over `String` and `Data` (UTF-8) that yields rows of fields: quoted fields with doubled quotes, embedded delimiters and line breaks inside quotes, CRLF and LF record ends, an optional final line break, and empty fields. Errors (a quote inside an unquoted field, an unclosed quote, text after a closing quote) carry line, column and byte offset.
Done when: every case in `csv-spectrum` passes and each RFC 4180 section 2 rule has a passing and a failing test.

## M2: Dialects and lenient mode
`CSV.Dialect`: delimiter (comma, semicolon, tab, pipe, or any single scalar that is not a quote or line break), quote character, record end on write, byte order mark handling, whitespace trimming, and a lenient mode that accepts the common malformations (a stray quote in an unquoted field, ragged rows) and reports each one as a warning instead of an error. `docs/DIALECTS.md` lists every lenient rule with an example.
Done when: unit tests cover every dialect option and every lenient rule, and strict mode still rejects each one.

## M3: Headers and rows
Header handling (first row, supplied, or none; duplicate and empty header names reported), `CSV.Row` with lookup by index and by name, and a check that every row has the header's field count (an error in strict mode, a warning in lenient).
Done when: unit tests cover each header mode, duplicates, and short and long rows in both modes.

## M4: Writer
A writer that quotes only when needed (or always, by option), doubles quotes, writes the dialect's record end, and never produces output its own strict reader rejects.
Done when: for 1,000 seeded random tables (fields with quotes, delimiters, CR, LF, CRLF, empty strings, and non-ASCII text) in each dialect, `read(write(table)) == table`.

## M5: Streaming
Read from a `FileHandle`, a `URL` or an `AsyncSequence` of bytes in chunks, with a quoted field or a multi-byte character split across chunk boundaries handled correctly. Memory stays flat on large input.
Done when: a test feeds every suite case split at every byte boundary and gets the same rows, and a 200 MB generated file reads with peak memory under 32 MB (measure on Linux in `scripts/check.sh`'s long mode; record it in `docs/PERF.md`).

## M6: Codable
`CSVDecoder` and `CSVEncoder` for flat `Codable` types: columns by header name or `CodingKeys`, optionals as empty fields, numbers, `Bool` (configurable spellings), `Date` (configurable strategy), `Decimal`, and nested types rejected with a clear error.
Done when: unit tests cover each supported type and each error, and decoding then encoding a suite file with a matching type gives back the same bytes in strict mode.

## M7: Performance
A benchmark (read and write 1,000,000 rows of 10 fields; record the times in `docs/PERF.md`) and a quick mode in `scripts/check.sh`. Optimize the reader's hot loop over UTF-8 bytes without unsafe code outside one documented file.
Done when: the benchmark runs in `scripts/check.sh` and `docs/PERF.md` records the numbers.

## M8: Documentation and 0.1.0
README API guide with examples verified against the real API, `CHANGELOG.md`, and tag `v0.1.0`.
Done when: the tag is pushed with CI green. Then list "Move to BITS-Freeware" under Needs the Maintainer.
