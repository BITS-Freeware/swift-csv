# 0004 — Header handling and `CSV.Row`

## Context

M3 adds header handling and a row type on top of the raw `[[String]]` reader. The reader already enforces a uniform field count against the first row (a `raggedRow` error in strict mode, a warning in lenient). M3 needs to decide how headers are chosen and how duplicate or empty header names are treated.

## Decision

- `CSV.parseTable(_:header:dialect:)` returns a `Table` (header names, `[Row]`, warnings). The header is chosen by `HeaderMode`: `.firstRow` (default — the first row is the header), `.supplied([String])` (every input row is a data row), or `.none` (no header; rows are looked up by index only).
- `CSV.Row` carries the header and its fields, with lookup by column index (`subscript`) and by name (`field(named:)`). A name lookup returns the first matching column, or `nil` when the name is absent or the row has no field at that column.
- Duplicate and empty header names are an error in strict mode and a warning in lenient mode (`duplicateHeaderName`, `emptyHeaderName`), reported at line 1 and the 1-based column of the name.
- A supplied header whose width differs from the first data row is a `raggedRow` error (strict) or warning (lenient).
- The existing parser-level `raggedRow` check (against the first row) is unchanged and covers short and long rows in both modes; the table layer does not re-check it.

## Consequences

- The raw `CSV.parse` / `parseWithWarnings` API is unchanged; `parseTable` is additive.
- `.none` and `.supplied` tables have no ragged-row check against a first row, so a supplied header's width is the only width constraint in those modes.
- Name lookup is first-match, so a duplicate header (lenient mode) resolves to the first column.
