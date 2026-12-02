# 0002 — location_coordinates.csv is a lenient-mode case

## Context

The vendored `location_coordinates.csv` (from csvkit's examples) contains an
unquoted field with literal quote characters in it:
`37<FFFD>36'37.8"N 121<FFFD>2'17.9"W` (the quotes are minute marks in
coordinates). Its expected JSON keeps them as literal content.

RFC 4180's ABNF says a non-quoted field is `*TEXTCHARS` and `TEXTCHARS`
excludes the quote character, so a quote inside an unquoted field is not
valid strict CSV. The roadmap requires strict mode to report exactly that
as `quoteInUnquotedField`.

## Decision

The strict reader rejects it. The conformance harness lists
`location_coordinates.csv` as a case that is expected to fail in strict mode
with `quoteInUnquotedField`; it is not skipped. It must pass in lenient mode
once M2 lands (stray quote in an unquoted field is a lenient rule there).

## Consequences

- M1's "every case passes" means: every case passes in the mode it targets —
  11 in strict, 1 listed as a lenient case.
- M2 must make the lenient reader accept this file and match its JSON.
