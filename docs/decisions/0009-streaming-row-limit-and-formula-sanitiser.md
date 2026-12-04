# 0009: Streaming row limit and opt-in formula sanitiser

## Context

The streaming parser keeps about 12 bytes of state per scalar of the current
row, and had no size cap, so one huge or unclosed quoted field could exhaust
memory. The encoder writes values verbatim, which lets untrusted text run as
a spreadsheet formula.

## Decision

- `Dialect.maxRowLength` (default 4,194,304 scalars, `nil` to disable) is
  enforced by `CSVStreamParser` only. The batch reader already holds the
  whole input, so it ignores the option. Exceeding it records
  `CSVError.Kind.limitExceeded` at the start of the row.
- `CSVEncoder(sanitizeFormulas:)` is off by default so encode/decode stays
  lossless. When on, text starting with `= + - @ tab CR` that is not a plain
  number gets a leading apostrophe.
- The writer quotes a leading U+FEFF and, for trimming dialects, fields with
  edge space or tab, to keep the round-trip guarantee true.

## Consequences

A new error kind can break exhaustive switches in callers. Files with a row
over 4 Mi scalars need `maxRowLength` raised. Sanitised output no longer
equals the input.
