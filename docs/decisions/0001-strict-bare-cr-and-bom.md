# 0001 — Strict reader: bare CR and BOM are errors

## Context

M1 defines the strict reader. RFC 4180 records end with CRLF; the roadmap
adds LF as an accepted record end. Two inputs are not covered by either:
a bare CR (CR not followed by LF), and a UTF-8 byte order mark at the start
of the input.

## Decision

In strict mode both are errors, reported with line, column and byte offset:

- A bare CR anywhere (quoted or unquoted) is `CSVError.Kind.bareCarriageReturn`.
- A BOM (EF BB BF) at byte offset 0 is `CSVError.Kind.byteOrderMark`.
  A BOM anywhere else is just field content.

BOM handling as an option (strip or reject) lands in M2 with `Dialect`.

## Consequences

- Strict output is deterministic for every byte sequence: no silent
  normalization.
- M2's lenient mode will accept both (bare CR becomes a record end; BOM is
  stripped when the dialect says so) and report them as warnings.
