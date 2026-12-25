# swift-csv

CSV for Swift (RFC 4180 and the common dialects): a strict reader, a
round-trip writer, header-aware rows, streaming reads with bounded memory,
and `Codable` encoding and decoding. No dependencies. Needs Swift 5.10 or
later; works on macOS 13+, iOS 16+, and Linux.

```swift
// Package.swift
.package(url: "https://github.com/BITS-Freeware/swift-csv.git", from: "0.2.0")
// and in your target:
.product(name: "CSV", package: "swift-csv")
```

```swift
import CSV
```

## Parsing

`CSV.parse` reads a `String` or `Data` (UTF-8) and returns the rows as
arrays of fields, header row included. Strict mode is the default: it
follows RFC 4180 (plus LF record ends) and reports every deviation as an
error carrying line, column, and byte offset.

```swift
let rows = try CSV.parse("name,age\nalice,30\nbob,41\n")
// [["name", "age"], ["alice", "30"], ["bob", "41"]]
```

Quoted fields, embedded delimiters and line breaks inside quotes, CRLF and
LF record ends, an optional final line break, and empty fields are all
handled:

```swift
let rows = try CSV.parse("\"Smith, John\",\"line1\nline2\",\n")
// [["Smith, John", "line1\nline2", ""]]
```

Errors carry a location, so you can point the user at the problem:

```swift
do {
    _ = try CSV.parse("a,b\nx\"y,z\n")
} catch let error as CSVError {
    print(error) // quoteInUnquotedField at line 2, column 2, byte offset 5
}
```

### Warnings (lenient mode)

`parseWithWarnings` returns the rows together with the warnings a lenient
reader recorded. In strict mode `warnings` holds at most the byte order mark
warning that `.stripWithWarning` asks for.

```swift
let result = try CSV.parseWithWarnings(text, dialect: Dialect(lenient: true))
for warning in result.warnings { print(warning) }
```

## Dialects

A `Dialect` is a value. The defaults describe plain RFC 4180 CSV (comma
delimiter, double-quote, CRLF record ends, BOM rejected, no trimming,
strict mode). Every option is independent:

```swift
var dialect = Dialect()
dialect.delimiter = ";"            // semicolon
dialect.recordEnd = .lf            // write LF between rows
dialect.bom = .strip               // strip a leading BOM
dialect.trim = true                // trim ASCII whitespace around unquoted fields
dialect.lenient = true             // accept common malformations as warnings
```

`recordEnd` is one of `.crlf`, `.lf`, `.cr`. `bom` is one of `.reject`,
`.strip`, `.stripWithWarning`. The delimiter and quote must each be a
single scalar that is not a line break and not the other; an invalid
dialect is an error.

Lenient mode accepts the common malformations (a stray quote in an
unquoted field, ragged rows, a BOM, duplicate or empty header names) and
reports each one as a warning instead of an error. Strict mode still
rejects each one. See `docs/DIALECTS.md` for every lenient rule with an
example.

## Headers and rows

`CSV.parseTable` returns a `Table`: the header names, the data rows, and
any lenient-mode warnings. The header mode is configurable:

```swift
// First row is the header (the default).
let table = try CSV.parseTable(text)

// The header is supplied; every input row is a data row.
let table = try CSV.parseTable(text, header: .supplied(["name", "age"]))

// The input has no header; rows are looked up by index only.
let table = try CSV.parseTable(text, header: .none)
```

Duplicate or empty header names are an error in strict mode and a warning
in lenient mode; there is no option to allow duplicates in strict mode. A
row whose field count differs from the header's is an error in strict mode
and a warning in lenient mode.

Each `Row` looks up a field by index or by name:

```swift
for row in table.rows {
    let name = row[0]                    // by index
    let age = row.field(named: "age")    // by name
}
```

## Writing

`CSV.write` writes a table to CSV bytes. A field is quoted only when it
contains the delimiter, the quote character, or a line break (or always,
with `alwaysQuote: true`). Quotes inside a quoted field are doubled. The
dialect's record end is written after every row, including the last. A lone
empty field is written as `""`, because many readers skip blank lines.

```swift
let data = CSV.write(
    header: ["name", "age"],
    rows: [["alice", "30"], ["bob", "41"]],
    dialect: dialect
)
```

The output is always accepted by the strict reader for the same dialect,
so `read(write(table)) == table` for any table. The writer quotes a field
that starts with U+FEFF (a reader would strip it as a byte order mark) and,
when the dialect trims, a field with leading or trailing space or tab.

## Streaming

For large files, `CSVStreamParser` reads in chunks and calls `onRow` once
per completed row. Memory is bounded by the longest row, not the size of
the source: the parser holds the current row and its fields plus at most
64 KB of the chunk being fed, however large that chunk is. `Dialect.maxRowLength` (default 4,194,304 scalars, `nil`
for no limit) stops the read with a `limitExceeded` error as soon as a
row (its record end not counted) passes it, whatever the chunk sizes, so
a hostile file with one huge or never-closed quoted field cannot exhaust
memory.
The `onRow` callback of the convenience readers may throw to stop early. A quoted field or a multi-byte
character split across chunk boundaries is handled correctly.

```swift
try CSVStreamParser.read(url: url) { row in
    print(row)
}
```

There are convenience entry points for a `URL`, an already-open
`FileHandle`, and an `AsyncSequence` of `Data` chunks (for example a
network stream). The chunk size is irrelevant to correctness.

```swift
// From a FileHandle.
try CSVStreamParser.read(fileHandle: handle) { row in print(row) }

// From an AsyncSequence of Data chunks.
try await CSVStreamParser.read(from: stream) { row in print(row) }
```

Or drive the parser yourself:

```swift
let parser = CSVStreamParser(dialect: dialect) { row in print(row) }
while let chunk = nextChunk() {
    parser.feed(chunk)
    if parser.error != nil { break }
}
parser.finish()
if let error = parser.error { throw error }
```

## Codable

`CSVDecoder` and `CSVEncoder` map rows to and from flat `Codable` types.
Columns are named after the coding keys. A `nil` optional is an empty field.
Supported types: `String`, numbers, `Bool` (configurable spellings), `Date`
(configurable strategy), `Decimal`, `URL`, and every type that is coded as a
single value, such as an enum with raw values or a `UUID`. Nested types are
rejected with a clear error. `[String: Int]` and other dictionaries work as rows
too.

```swift
struct Person: Codable {
    let name: String
    let age: Int
    let email: String?
}

let decoder = CSVDecoder()
let people = try decoder.decode(Person.self, from: data)

let encoder = CSVEncoder()
let bytes = try encoder.encode(people)
```

`Bool` and `Date` are configurable:

```swift
let decoder = CSVDecoder(
    bool: CSVDecoder.BoolStrategy(trueString: "Y", falseString: "N"),
    date: .iso8601
)
```

`CSVDecoder.decode(_:from: Data)` rejects invalid UTF-8 with an
`invalidUTF8` error, like `CSV.parse`. Arrays and nested types (including
optionals of them) are not supported and throw `notFlat`. An error that your
type's own `init(from:)` throws is passed on as it is. Non-finite `Double`s are
written as `nan`, `inf`, and `-inf`, and read back by the decoder.

### Formula injection

A spreadsheet runs a cell that starts with `=`, `+`, `-`, `@`, a tab,
or a line break as a formula. If you export untrusted text and people open the
file in Excel, Numbers, or Sheets, a value such as `=cmd|' /C calc'!A0` can run commands.
By default `CSVEncoder` writes values verbatim, so that decoding gives back
exactly what you encoded. Turn on the opt-in sanitiser for such exports:

```swift
let encoder = CSVEncoder(sanitizeFormulas: true)
```

It prefixes risky text fields with an apostrophe. Plain decimal numbers
such as `-5`, `+1.5` or `-1e5` are left alone; other signed text, `-inf`
and `-nan` included, is prefixed. The data then differs from the input, so do not use
it for files you read back with `CSVDecoder`.

`Date` strategies: `.iso8601`, `.iso8601WithFractionalSeconds`,
`.formatted(String)` (a `DateFormatter` format; it uses the system's time zone
unless the format has one), `.secondsSince1970` (Unix time), and
`.unixTimestamp` (whole seconds since 2001-01-01, kept as 0.1.0 wrote it; not Unix time).

## Errors and warnings

`CSVError` and `CSVWarning` each carry a `kind`, an optional `line`,
`column` (in scalars) and `byteOffset`, and a `message`. Error kinds:
`quoteInUnquotedField`, `unclosedQuote`, `textAfterClosingQuote`,
`bareCarriageReturn`, `byteOrderMark`, `invalidUTF8`, `raggedRow`,
`emptyHeaderName`, `duplicateHeaderName`, `invalidDialect`, `invalidField`,
`missingColumn`, `notFlat`, and `limitExceeded` (`notImplemented` is no longer
thrown). Warning
kinds are the input problems lenient mode accepts: `quoteInUnquotedField`,
`unclosedQuote`, `textAfterClosingQuote`, `bareCarriageReturn`,
`byteOrderMark`, `raggedRow`, `emptyHeaderName`, `duplicateHeaderName`.
The other error kinds (`invalidUTF8`, `limitExceeded`, and the
dialect and `Codable` kinds) are errors in both modes.

## Building and testing

```sh
swift build
swift test
```

`scripts/check.sh` runs what CI runs. `scripts/check.sh quick` also runs
the benchmark. See `docs/PERF.md` for the recorded numbers.

## Web Pages

- [swift-csv on bristleconeit.com](https://bristleconeit.com/freeware/swift-csv/): what it does, how to install it, and the release notes

## License

MIT. See `LICENSE`.
