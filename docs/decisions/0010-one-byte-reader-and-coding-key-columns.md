# 0010 — One reader over bytes, and columns from the coding keys

## Context

A review for 0.2.0 found three problems with a common shape: a second source of
truth that had to agree with the first one.

- **Columns.** Decision 0007 took the header from `Mirror`, because it held that
  a synthesized `encode(to:)` says nothing about a `nil` optional. It does: it
  calls `encodeIfPresent(_:forKey:)`, whose default implementation skips `nil`.
  The property names from `Mirror` are not the coding keys, so a column renamed
  in `CodingKeys` was written empty and its data was lost.
- **Readers.** The batch reader and the streaming reader were two copies of one
  state machine over decoded scalars (12 bytes for each scalar of input). They
  had drifted: only one of them gave a position for bad UTF-8.
- **Fields.** Each scalar type was listed by hand, so an enum with raw values, a
  `UUID`, or any other type coded as a single value was refused as not flat.

## Decision

- The columns are the coding keys in the order in which the rows first write
  them. The row's container implements every `encodeIfPresent` overload and
  records an empty field for `nil`. A column that first appears in a later row
  is added at the end, and earlier rows get an empty field for it.
- `CSV.parse` runs on `CSVStreamParser`, which works on the UTF-8 bytes. Runs of
  ordinary content are skipped without decoding and copied once. Columns in
  errors are counted in scalars only when an error or a warning needs one.
- A field is a `Decoder` or an `Encoder` with a single-value container. Asking
  it for a keyed or an unkeyed container is the `notFlat` error.
- Errors that a row type throws are passed on. 0.1.0 replaced them with
  `notImplemented`, which hid the reason.

## Consequences

- Files written from types with renamed keys have other column names than with
  0.1.0, and hold the data.
- The reader is seven times as fast in the benchmark (`docs/PERF.md`), and a row
  is delivered at its line feed, not one byte later.
- Bad UTF-8 is reported after the errors before it, by both readers.
