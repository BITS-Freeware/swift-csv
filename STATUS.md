# Status

- **Current milestone:** M4 (writer) — done locally, pending push.
- **Last done:** M4 writer: `CSV.write` quotes only when needed (or always), doubles quotes, writes the dialect's record end after every row (incl. last). Round-trip `read(write(table)) == table` for 1,000 seeded random tables in each of 5 dialects. Bare CR inside a quoted field is content; bare CR outside quotes is a record terminator only in the CR dialect. Decision 0005. 78 tests green.
- **Next step:** run `scripts/check.sh`, commit and push M4, check CI.
- **Blocked on:** nothing.

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars) and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case. Decision 0003: lenient reuses the strict parser with a flag; the upstream CSV/JSON phone-number mismatch is documented, not edited.
- The vendored `location_coordinates.csv` phone number (`2095257564`) disagrees with its own JSON (`1234567890`) — an upstream data inconsistency, verified against max-mapper/csv-spectrum.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-02: M4 done locally; `CSV.write` (quote-when-needed / always, doubled quotes, record end after every row), round-trip 1,000 seeded tables × 5 dialects, bare-CR semantics, decision 0005, 78 tests green.
- 2026-12-02: M3 done locally; `parseTable`/`HeaderMode`/`Row`/`Table`, duplicate+empty header handling, decision 0004, 66 tests green.
- 2026-12-02: M2 pushed (bb51d9d); also untracked the `.build/` artifacts that were committed by mistake in M1 (64801aa, no history rewrite). 44 tests green locally.
- 2026-12-02: M1 pushed; strict reader + RFC 4180 §2 tests, 23 tests green locally.
- 2026-12-02: M0 pushed (4af57fc); CI green on ubuntu-latest and macos-latest. M0 done.
- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
