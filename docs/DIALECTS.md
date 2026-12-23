# Dialects and Lenient Mode

A `Dialect` describes how the input is delimited and quoted and how strictly
it is parsed. Every option is independent; the defaults describe plain RFC
4180 CSV.

```swift
let d = Dialect(
    delimiter: ",",        // field delimiter (any single scalar)
    quote: "\"",           // quote character (any single scalar)
    recordEnd: .crlf,      // what the writer emits between rows
    bom: .reject,          // how a leading BOM is handled
    trim: false,           // trim ASCII whitespace around unquoted fields
    lenient: false         // accept malformations as warnings
)
```

## Options

### `delimiter`

The field delimiter. Defaults to `,`. It must be a single Unicode scalar that
is not a line break (LF or CR) and not the quote character. Multi-byte
scalars are supported (for example an em dash). An invalid delimiter is
rejected with `CSVError.Kind.invalidDialect` before any parsing.

### `quote`

The quote character. Defaults to `"`. It must be a single Unicode scalar that
is not a line break and not the delimiter. A quoted field may contain the
delimiter, the quote (doubled to escape it), and line breaks.

### `recordEnd`

The record end the **writer** emits after each row: `.crlf`, `.lf`, or `.cr`.
The reader accepts CRLF and LF whatever this setting is. It accepts a bare CR
with `.cr`, and in lenient mode (with a warning).

### `bom`

How a byte order mark (U+FEFF) at the start of the input is handled:

- `.reject` (default) — a BOM is an error (`byteOrderMark`).
- `.strip` — a BOM is removed silently.
- `.stripWithWarning` — a BOM is removed and reported as a warning.

### `trim`

When `true`, ASCII whitespace (space and tab) is removed from around
**unquoted** fields. Quoted fields are never trimmed, so `" a "` keeps its
spaces.

### `lenient`

When `true`, the common malformations below are accepted and reported as
`CSVWarning` values instead of throwing. Strict mode (the default) rejects
each of them with the matching `CSVError`.

## Lenient rules

Each rule is the lenient counterpart of a strict-mode error. In lenient mode
the offending content is kept and a warning is recorded with the position
(1-based line, 1-based column in Unicode scalars, 0-based byte offset) where
the problem was found.

| Rule | Strict error | Lenient behavior |
| --- | --- | --- |
| A quote inside an unquoted field | `quoteInUnquotedField` | the quote is kept as content; one warning per stray quote |
| A quoted field never closed | `unclosedQuote` | the field is kept to end of input; one warning at the end |
| Text after a closing quote | `textAfterClosingQuote` | the text is kept as content; one warning at the first extra character |
| A CR not part of a CRLF | `bareCarriageReturn` | the CR is treated as a record end; one warning per bare CR |
| A BOM at the start | `byteOrderMark` | the BOM is stripped (per `bom`); a warning with `.stripWithWarning` |
| A row with a different field count than the header | `raggedRow` | the row is kept; one warning at the row's start |

`CSV.parseWithWarnings(_:dialect:)` returns a `ParseResult` with the `rows`
and the `warnings`. In strict mode `warnings` is always empty.

## Positions

Error and warning positions use the same convention as the strict reader:

- `line` — 1-based line number.
- `column` — 1-based column, counted in Unicode scalars.
- `byteOffset` — 0-based offset in the UTF-8 encoding of the input.
