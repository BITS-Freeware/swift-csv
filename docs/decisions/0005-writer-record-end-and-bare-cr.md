# 0005 — Writer record end and bare-CR semantics

## Context

M4 adds a writer that must satisfy `read(write(table)) == table` for 1,000 seeded
random tables in each dialect. Two behaviors had to be pinned down so the writer's
output always round-trips through the strict reader:

1. Whether the writer emits the record end after the *last* row.
2. How a bare CR is treated, in quoted and unquoted contexts, across dialects.

## Decision

- **The writer emits the dialect's record end after every row, including the last.**
  A final row of all-empty fields would otherwise produce zero bytes and be lost,
  breaking round-trip. A trailing record end at EOF is *not* parsed as a spurious
  empty row (the parser already treats it that way; see
  `testTrailingLineBreakIsOptional`), so this is safe and lossless.

- **A bare CR inside a quoted field is always content, never a record separator.**
  The field is quoted precisely because it contains a line break, so the CR is data.
  The `bareCarriageReturn` rule therefore applies only to *unquoted* context. This is
  the correct RFC 4180 reading and is required for the writer's own output to
  round-trip.

- **A bare CR outside quotes is a record terminator when `dialect.recordEnd == .cr`**
  (and is an error/warning otherwise, per the dialect). This makes the strict reader
  dialect-aware so it accepts the writer's CR-dialect output.

## Consequences

- Round-trip holds in every dialect, including the CR dialect and the
  tab/quote dialect.
- The writer's output always ends with a record end; consumers should not assume a
  file lacks a trailing newline.
- The `bareCarriageReturn` error/warning now fires only for unquoted bare CRs in
  dialects whose record end is not a bare CR.
