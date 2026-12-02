# Status

- **Current milestone:** M3 (headers and rows) — next.
- **Last done:** M2: dialects and lenient mode. `CSV.Dialect` (delimiter, quote, record end, BOM, trim, lenient), `CSVWarning`, `CSV.ParseResult` + `parseWithWarnings`, `docs/DIALECTS.md`, decision 0003. Parser is dialect-driven and scalar-based (multi-byte delimiter/quote). Lenient accepts each malformation as a warning; strict still rejects each. `location_coordinates.csv` passes in lenient mode. 44 tests green.
- **Next step:** M3: map rows to/from `Codable` types (header-driven), per ROADMAP.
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

- 2026-12-02: M2 pushed; dialects + lenient mode, `docs/DIALECTS.md`, decision 0003, 44 tests green locally.
- 2026-12-02: M1 pushed; strict reader + RFC 4180 §2 tests, 23 tests green locally.
- 2026-12-02: M0 pushed (4af57fc); CI green on ubuntu-latest and macos-latest. M0 done.
- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
