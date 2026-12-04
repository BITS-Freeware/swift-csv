# Status

- **Current milestone:** M8 (Documentation and 0.1.0) — done. All milestones complete.
- **Last done:** M8: README API guide (examples guarded by `READMEExampleTests`), `CHANGELOG.md`, and tag `v0.1.0` pushed with CI green (45bde5d).
- **Next step:** none — swift-csv 0.1.0 is released.
- **Blocked on:** nothing.

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars) and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case. Decision 0003: lenient reuses the strict parser with a flag; the upstream CSV/JSON phone-number mismatch is documented, not edited.
- The vendored `location_coordinates.csv` phone number (`2095257564`) disagrees with its own JSON (`1234567890`) — an upstream data inconsistency, verified against max-mapper/csv-spectrum.
- README examples are guarded by `READMEExampleTests` so the docs cannot drift from the API.

## Needs the Maintainer

- Audit follow-ups needing a decision (breaking, so not done): an option to allow duplicate header names; array and nested support in `CSVDecoder`; Swift 6 language mode; whether `CSVStreamParser` should become `Sendable` (it is a mutable class).
- Check that the default `Dialect.maxRowLength` (4,194,304 scalars) suits real uses.
- `.unixTimestamp` now uses the 1970 epoch (it used the 2001 reference date): a behavior change for stored data; call it out in the next release notes.

## Log

- 2026-12-04: Audit verification: strict UTF-8 in every reader, absolute streaming byte offsets, decoder no longer traps on out-of-range integers or short lenient rows, strict `Decimal`, Unix-epoch `.unixTimestamp`, U+FEFF dialects rejected; seeded property, differential and fuzz tests. 166 tests green.
- 2026-12-04: Audit fixes: streaming row limit, writer quotes BOM and trim edge cases, strict UTF-8 in the decoder, opt-in formula sanitiser, throwing `onRow`, `Sendable`, 5.10 CI job. 145 tests green.
- 2026-12-03: Point the CHANGELOG release link at BITS-Freeware/swift-csv; the move is done.
- 2026-12-02: M8 done (4461835 + 45bde5d). README API guide (examples guarded by `READMEExampleTests`), `CHANGELOG.md`, tag `v0.1.0` pushed with CI green. 127 tests green. All milestones complete; "Move to BITS-Freeware" listed under Needs the Maintainer.
- 2026-12-02: M8 in progress (4461835). README API guide with examples verified against the real API (11 guard tests), `CHANGELOG.md` for 0.1.0. 127 tests green. Tag `v0.1.0` next.
- Older entries moved to `docs/LOG.md`.
