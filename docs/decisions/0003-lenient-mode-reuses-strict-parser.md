# 0003 — Lenient mode reuses the strict parser and reports warnings

## Context

M2 adds a `Dialect` (delimiter, quote, record end, BOM handling, whitespace
trimming, lenient mode) and a lenient mode that accepts the common
malformations and reports each as a warning instead of an error. The strict
reader (M1) already rejects each malformation with a typed `CSVError`.

Two design questions:

1. Should lenient mode be a separate parser, or the same parser with a flag?
2. The vendored `location_coordinates.csv` (a lenient case, decision 0002)
   has a data inconsistency: its CSV says the phone number is `2095257564`
   while its own expected JSON says `1234567890`. Verified against upstream
   `max-mapper/csv-spectrum` — the inconsistency is in the suite itself, not
   an artifact of vendoring.

## Decision

1. **One parser, a `lenient` flag.** The parser is dialect-driven and
   operates on decoded Unicode scalars (with a parallel byte-offset table so
   multi-byte delimiters and quotes work and columns count scalars). In
   strict mode each malformation throws the matching `CSVError`; in lenient
   mode the same code path records a `CSVWarning` and keeps the content.
   This keeps strict and lenient behavior in lockstep: a malformation is
   either an error or a warning, never silently accepted.

2. **The lenient test verifies the rule, not the whole file.** Because the
   upstream CSV/JSON pair disagrees on the phone number, the lenient
   conformance test for `location_coordinates.csv` asserts that the field
   exercising the lenient rule (Location Coordinates, with stray quotes)
   matches the JSON exactly, that the other consistent fields match, and
   that strict mode still rejects the file. The phone number is documented as
   a known upstream data inconsistency and is not asserted. The vendored
   data is never edited.

## Consequences

- `CSV.parseWithWarnings` returns a `ParseResult` (rows + warnings); strict
  mode always yields empty warnings.
- `CSVError` gains `invalidDialect` (with a message) for a bad dialect, and a
  `message` field for non-positional errors.
- The parser tracks row-start positions so a ragged-row error/warning points
  at the row's first column, not the end of the row.
- The upstream data inconsistency is recorded here and in the test so a
  future re-vendoring from upstream does not look like a regression.
